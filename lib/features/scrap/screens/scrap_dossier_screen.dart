import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:abc_app/core/network/api_error.dart';import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';
import 'package:abc_app/features/scrap/services/scrap_service.dart';
import 'package:abc_app/features/scrap/widgets/disposal_dossier_document.dart';

/// F08 — the disposal dossier of an approved scrap order.
///
/// The dossier is the Vietnamese tax record of the loss (Nghị định 320/2025/NĐ-CP, Thông tư
/// 173/2013/TT-BTC). The screen shows what the server assembled and lets the Owner fill in the
/// parts that are still missing.
class ScrapDossierScreen extends StatefulWidget {
  const ScrapDossierScreen({super.key, required this.scrapOrderId});

  final String scrapOrderId;

  @override
  State<ScrapDossierScreen> createState() => _ScrapDossierScreenState();
}

class _ScrapDossierScreenState extends State<ScrapDossierScreen> {
  final _service = ScrapService();

  DisposalDossierReport? _report;
  ScrapOrder? _order;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isEditing = false;
  bool _showPreview = false;
  String? _error;
  String? _notice;

  ScrapCauseCode? _causeCode;
  DisposalMethod? _disposalMethod;
  DateTime? _disposalDate;
  final _causeDetailController = TextEditingController();
  final _witnessNamesController = TextEditingController();
  final _provisionController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _causeDetailController.dispose();
    _witnessNamesController.dispose();
    _provisionController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getScrapDossierReport(widget.scrapOrderId),
        _service.getScrapOrder(widget.scrapOrderId),
      ]);
      final report = results[0] as DisposalDossierReport;
      final order = results[1] as ScrapOrder;
      if (!mounted) return;
      setState(() {
        _report = report;
        _order = order;
        _causeCode = report.step3Decision.causeCode;
        _causeDetailController.text = report.step3Decision.causeDetail ?? '';
        _disposalMethod = report.step3Decision.disposalMethod;
        _disposalDate = report.step5Disposal.actualDate;
        _witnessNamesController.text = report.step3Decision.witnesses.join(', ');
        _provisionController.text = report.taxFields.provisionAmount.toStringAsFixed(0);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Writes the parts the Owner filled in back to the order.
  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await _service.recordScrapDossier(
        widget.scrapOrderId,
        causeCode: _causeCode,
        causeDetail: _causeDetailController.text,
        disposalMethod: _disposalMethod,
        disposalDate: _disposalDate,
        witnessNames: _witnessNamesController.text,
        provisionAmount: double.tryParse(_provisionController.text),
      );
      await _load();
      if (!mounted) return;
      setState(() {
        _isEditing = false;
        _notice = 'Đã cập nhật hồ sơ tiêu hủy.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// Records the day the goods were physically destroyed.
  ///
  /// The day is the server's today: sending the date the Owner typed in the form would file an
  /// old day as the day of the destruction.
  Future<void> _confirmDisposal() async {
    final order = _order;
    if (order == null || !_canConfirmDisposal) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận tiêu hủy'),
        content: const Text(
          'Xác nhận hàng trên phiếu này đã được tiêu hủy thật? Tồn kho sẽ giảm đúng số lượng đã duyệt và thao tác không thể hoàn tác.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xác nhận tiêu hủy'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await _service.confirmScrapDisposal(widget.scrapOrderId);
      await _load();
      if (!mounted) return;
      setState(() => _notice = 'Đã xác nhận tiêu hủy. Tồn kho đã được cập nhật.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// An approved order stays in the stock until the goods are physically destroyed. Only the
  /// Owner records that day, once.
  bool get _canConfirmDisposal =>
      _order?.status == ScrapStatus.completed &&
      _order?.disposalDate == null &&
      AuthService.isOwner &&
      AuthService.hasPermission(AppPermissions.scrapApprove);

  /// Builds the PDF and hands it to the system share sheet.
  Future<void> _sharePdf() async {
    final report = _report;
    if (report == null) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final bytes = await DisposalDossierDocument.buildBytes(report);
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'bien-ban-tieu-huy-${report.scrapCode}.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Hồ sơ tiêu hủy'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                ),
              )
            : report == null
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MessageBanner(
                          message: _error ?? 'Không tìm thấy hồ sơ tiêu hủy.',
                          isError: true,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_error != null) MessageBanner(message: _error!, isError: true),
                      if (_notice != null) MessageBanner(message: _notice!),
                      _buildHeader(report),
                      const SizedBox(height: 12),
                      _buildSteps(report),
                      const SizedBox(height: 12),
                      _buildTaxCard(report),
                      const SizedBox(height: 12),
                      _buildActions(),
                      if (_showPreview) _buildPreview(report),
                    ],
                  ),
      ),
    );
  }

  Widget _buildHeader(DisposalDossierReport report) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'HỒ SƠ TIÊU HỦY HÀNG HÓA',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          _Row(label: 'Số phiếu', value: report.scrapCode),
          _Row(label: 'Doanh nghiệp', value: report.businessName),
          _Row(label: 'Địa chỉ', value: report.businessAddress ?? 'Chưa ghi nhận'),
          _Row(
            label: 'Mã số thuế',
            value: report.taxFields.businessTaxCode ?? 'Chưa ghi nhận',
          ),
        ],
      ),
    );
  }

  Widget _buildSteps(DisposalDossierReport report) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Các bước hồ sơ',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primary),
          ),
          const SizedBox(height: 8),
          _Row(label: 'Trưởng hội đồng', value: _orMissing(report.step1Council.leader)),
          _Row(label: 'Người đại diện', value: _orMissing(report.step1Council.accountant)),
          _Row(label: 'Người giám sát', value: _orMissing(report.step1Council.supervisor)),
          _Row(label: 'Tên hàng hóa', value: _orMissing(report.step2Inspection.productName)),
          _Row(label: 'Mã sản phẩm (SKU)', value: _orMissing(report.step2Inspection.sku)),
          _Row(label: 'Số lô', value: _orMissing(report.step2Inspection.lotNumber)),
          _Row(
            label: 'Số lượng hủy',
            value: '${report.step2Inspection.quantity}',
          ),
          _Row(
            label: 'Tổng giá trị tổn thất',
            value: formatMoney(report.taxFields.totalLossValue),
          ),
          _Row(
            label: 'Nguyên nhân',
            value: report.step3Decision.causeCode?.label ?? 'Chưa ghi nhận',
          ),
          if (report.step3Decision.causeDetail != null &&
              report.step3Decision.causeDetail!.isNotEmpty)
            _Row(label: 'Chi tiết', value: report.step3Decision.causeDetail!),
          _Row(
            label: 'Phương thức tiêu hủy',
            value: report.step3Decision.disposalMethod?.label ?? 'Chưa ghi nhận',
          ),
          _Row(
            label: 'Thành viên hội đồng',
            value: report.step3Decision.witnesses.isEmpty
                ? 'Chưa ghi nhận'
                : report.step3Decision.witnesses.join(', '),
          ),
          _Row(
            label: 'Ngày tiêu hủy thực tế',
            value: formatDay(report.step5Disposal.actualDate),
          ),
          _Row(
            label: 'Người xác nhận',
            value: _orMissing(report.step5Disposal.confirmedBy),
          ),
        ],
      ),
    );
  }

  Widget _buildTaxCard(DisposalDossierReport report) {
    final canEdit = AuthService.isOwner &&
        AuthService.hasPermission(AppPermissions.scrapApprove);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Thông tin thuế',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primary),
          ),
          const SizedBox(height: 8),
          _Row(
            label: 'Tổng giá trị tổn thất',
            value: formatMoney(report.taxFields.totalLossValue),
          ),
          _Row(
            label: 'Đã được bồi thường',
            value: formatMoney(report.taxFields.compensatedAmount),
          ),
          _Row(
            label: 'Đã trích lập dự phòng',
            value: formatMoney(report.taxFields.provisionAmount),
          ),
          _Row(
            label: 'Tổn thất được trừ',
            value: formatMoney(report.taxFields.deductibleLoss),
          ),
          if (report.taxFields.taxLegislation.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              report.taxFields.taxLegislation,
              style: const TextStyle(fontSize: 11, color: AppTheme.muted),
            ),
          ],
          if (canEdit) ...[
            const SizedBox(height: 12),
            if (_isEditing) ...[
              DropdownButtonFormField<ScrapCauseCode>(
                initialValue: _causeCode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Nguyên nhân hủy hàng'),
                items: ScrapCauseCode.values
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(value.label, style: const TextStyle(fontSize: 14)),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _causeCode = value),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _causeDetailController,
                maxLength: 500,
                style: const TextStyle(fontSize: 14),
                decoration: const InputDecoration(labelText: 'Chi tiết lý do hư hỏng'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<DisposalMethod>(
                initialValue: _disposalMethod,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Phương thức tiêu hủy'),
                items: DisposalMethod.selectable
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(value.label, style: const TextStyle(fontSize: 14)),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _disposalMethod = value),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _witnessNamesController,
                style: const TextStyle(fontSize: 14),
                decoration: const InputDecoration(
                  labelText: 'Thành viên hội đồng (cách nhau bằng dấu phẩy)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _provisionController,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 14),
                decoration: const InputDecoration(labelText: 'Số tiền đã trích lập dự phòng'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _save,
                      child: const Text('Lưu'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSaving
                          ? null
                          : () => setState(() => _isEditing = false),
                      child: const Text('Hủy'),
                    ),
                  ),
                ],
              ),
            ] else
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => setState(() => _isEditing = true),
                  child: const Text('Sửa thông tin hồ sơ'),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildActions() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _isSaving ? null : _sharePdf,
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
            label: const Text('Tải / chia sẻ PDF biên bản'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => setState(() => _showPreview = !_showPreview),
            icon: Icon(
              _showPreview ? Icons.visibility_off_rounded : Icons.visibility_rounded,
              size: 18,
            ),
            label: Text(_showPreview ? 'Ẩn xem trước' : 'Xem trước biên bản'),
          ),
        ),
        if (_canConfirmDisposal) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isSaving ? null : _confirmDisposal,
              icon: const Icon(Icons.event_available_rounded, size: 18),
              label: const Text('Xác nhận tiêu hủy'),
            ),
          ),
        ],
      ],
    );
  }

  /// The same document as the PDF, page by page, so the Owner checks it before printing.
  Widget _buildPreview(DisposalDossierReport report) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: AppTheme.border),
          borderRadius: BorderRadius.circular(10),
        ),
        clipBehavior: Clip.antiAlias,
        height: 480,
        child: PdfPreview(
          build: (_) => DisposalDossierDocument.buildBytes(report),
          allowPrinting: false,
          allowSharing: false,
          canChangePageFormat: false,
          canChangeOrientation: false,
          canDebug: false,
          useActions: false,
          pdfFileName: 'bien-ban-tieu-huy-${report.scrapCode}.pdf',
        ),
      ),
    );
  }

  String _orMissing(String? value) =>
      (value == null || value.isEmpty) ? 'Chưa ghi nhận' : value;
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
