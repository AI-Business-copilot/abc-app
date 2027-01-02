import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/lot_handling_text.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/models/vendor_return_models.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';

/// F08 → F06 — a return slip for one lot: the goods go back to the supplier and its debt drops.
///
/// The lot fills in the slip: its supplier, the units on hand, the price per unit of the refund
/// and a note saying what was filled in and what still needs a look. The staff still confirms
/// the handover before the slip is written.
class VendorReturnScreen extends StatefulWidget {
  const VendorReturnScreen({super.key, required this.lotItem});

  final LotItem lotItem;

  @override
  State<VendorReturnScreen> createState() => _VendorReturnScreenState();
}

class _VendorReturnScreenState extends State<VendorReturnScreen> {
  final _service = LotsService();
  final _quantityController = TextEditingController();
  final _priceController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _confirmedHandover = false;
  String? _error;

  VendorReturnLotSource? _source;
  List<VendorReturnSupplier> _suppliers = const [];
  String? _supplierId;
  String _sourceKind = 'SELLABLE';

  /// The units available for the chosen source.
  int get _available => _sourceKind == 'DAMAGED_STOCK'
      ? (_source == null ? 0 : (_source!.stock - _source!.quarantined).clamp(0, 1 << 30) + _source!.defective)
      : (_source?.quantityOnHand ?? 0);

  int get _quantity => int.tryParse(_quantityController.text.trim()) ?? 0;
  double get _price => double.tryParse(_priceController.text.trim()) ?? 0;
  double get _total => _quantity * _price;

  bool get _canCreate =>
      AuthService.isOwner || AuthService.hasPermission(AppPermissions.vendorReturnsCreate);

  @override
  void initState() {
    super.initState();
    if (_canCreate) {
      _load();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final source = await _service.getReturnLotSource(widget.lotItem.id);
      List<VendorReturnSupplier> suppliers = const [];
      try {
        suppliers = await _service.getReturnSuppliers();
      } catch (_) {
        // The supplier of the lot is still offered even when the list fails.
      }
      if (!mounted) return;
      // Within the supplier's cap: an eligible lot is filled in with what can still go back.
      final info = source.returnInfo;
      final qty = info.status == 'ELIGIBLE' && info.returnableQty > 0
          ? (source.quantityOnHand < info.returnableQty ? source.quantityOnHand : info.returnableQty)
          : source.quantityOnHand;
      final refundPct = info.status == 'ELIGIBLE' ? info.refundPct : null;
      final unitPrice = refundPct == null
          ? (source.receiptUnitCost ?? source.unitCost)
          : source.unitCost * refundPct / 100;
      setState(() {
        _source = source;
        _suppliers = suppliers;
        _supplierId = suppliers.any((s) => s.id == source.supplierId) ? source.supplierId : null;
        _quantityController.text = '$qty';
        _priceController.text = '${unitPrice.round()}';
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _isLoading = false;
      });
    }
  }

  /// Why the lot cannot go back under its terms today, or null when it can (or nobody knows them).
  String? get _termsWarning {
    final info = _source?.returnInfo;
    if (info == null) return null;
    switch (info.status) {
      case 'NOT_YET':
        return 'Lô chưa tới khoảng được trả theo chính sách (từ ngày ${lotDayText(info.opensOn)}). Chỉ lập phiếu nếu nhà cung cấp đồng ý nhận sớm.';
      case 'WINDOW_PASSED':
        return 'Lô đã quá hạn trả theo chính sách (hạn chót ${lotDayText(info.deadline)}). Chỉ lập phiếu nếu nhà cung cấp đồng ý ngoại lệ.';
      case 'CAP_REACHED':
        return 'Đã dùng hết hạn mức trả của nhà cung cấp trong kỳ. Chỉ lập phiếu nếu nhà cung cấp đồng ý ngoại lệ.';
      case 'BELOW_MIN_ORDER':
        return 'Đơn đặt ${info.orderedQty ?? '?'} dưới mức tối thiểu ${info.minOrderQty ?? '?'} của chính sách nên lô không được trả cận date. Chỉ lập phiếu nếu nhà cung cấp đồng ý ngoại lệ.';
      default:
        return null;
    }
  }

  Future<void> _submit() async {
    final source = _source;
    if (source == null) return;
    if (_supplierId == null) {
      setState(() => _error = 'Vui lòng chọn Nhà cung cấp.');
      return;
    }
    if (_quantity <= 0 || _quantity > _available) {
      setState(() => _error = 'Số lượng xuất trả phải từ 1 đến $_available.');
      return;
    }
    if (!_confirmedHandover) {
      setState(() => _error = 'Vui lòng tick xác nhận đã kiểm tra hàng xuất trả trước khi hoàn tất.');
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final record = await _service.createVendorReturn(
        supplierId: _supplierId!,
        receiptId: source.receiptId,
        items: [
          (
            variantId: source.variantId,
            lotItemId: source.lotItemId,
            returnQty: _quantity,
            returnUnitPrice: _price,
            source: _sourceKind,
          ),
        ],
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xuất trả NCC phiếu ${record.returnCode} và cập nhật công nợ.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = _source;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Xuất trả hàng nhà cung cấp'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: !_canCreate
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: MessageBanner(
                  message: 'Tài khoản hiện tại không có quyền tạo phiếu xuất trả Nhà cung cấp (vendor_returns.create).',
                  isError: true,
                ),
              )
            : _isLoading
                ? const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                    ),
                  )
                : source == null
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: MessageBanner(message: _error ?? 'Không tải được thông tin lô hàng.', isError: true),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (_error != null) ...[
                            MessageBanner(message: _error!, isError: true),
                            const SizedBox(height: 12),
                          ],
                          if (_termsWarning != null) ...[
                            MessageBanner(message: _termsWarning!),
                            const SizedBox(height: 12),
                          ],
                          _buildLotCard(source),
                          const SizedBox(height: 12),
                          _buildForm(source),
                        ],
                      ),
      ),
    );
  }

  Widget _buildLotCard(VendorReturnLotSource source) {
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
            '${source.productName} · ${source.sku}',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.primary),
          ),
          const SizedBox(height: 3),
          Text(
            'Lô ${source.lotNumber} · HSD ${source.expirationDate ?? '—'}',
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          const SizedBox(height: 3),
          Text(
            'Tồn bán: ${source.quantityOnHand} · Đã cách ly: ${source.quarantined}'
            '${source.defective > 0 ? ' (${source.defective} lỗi)' : ''} · Đã trả trước: ${source.returnedQuantity}',
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          const SizedBox(height: 3),
          Text(
            '${lotReturnStatusLabels[source.returnInfo.status] ?? source.returnInfo.status} · '
            '${returnTermsLine(source.returnInfo)}',
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(VendorReturnLotSource source) {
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
          DropdownButtonFormField<String>(
            initialValue: _supplierId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Nhà cung cấp'),
            items: _suppliers
                .map(
                  (supplier) => DropdownMenuItem(
                    value: supplier.id,
                    child: Text(
                      supplier.phone.isEmpty ? supplier.name : '${supplier.name} (${supplier.phone})',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() => _supplierId = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _sourceKind,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Nguồn xuất'),
            items: [
              DropdownMenuItem(
                value: 'SELLABLE',
                child: Text('Tồn kho bán được (${source.quantityOnHand})', style: const TextStyle(fontSize: 13.5)),
              ),
              DropdownMenuItem(
                value: 'DAMAGED_STOCK',
                child: Text(
                  'Kho hàng lỗi (${source.defective} trong ${source.quarantined} đã cách ly)',
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
            ],
            onChanged: (value) => setState(() => _sourceKind = value ?? 'SELLABLE'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _quantityController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: 'SL trả', helperText: 'Tối đa $_available'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _priceController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Đơn giá trả (₫)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Text('Giá trị phiếu xuất trả', style: TextStyle(fontSize: 12.5, color: AppTheme.muted)),
              ),
              Text(
                formatMoney(_total),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.primary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          CheckboxListTile(
            value: _confirmedHandover,
            onChanged: (value) => setState(() => _confirmedHandover = value ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: const Text(
              'Tôi xác nhận đã kiểm đếm hàng xuất trả và đối chiếu xong với Nhà cung cấp.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSaving ||
                      !_confirmedHandover ||
                      _supplierId == null ||
                      _quantity <= 0 ||
                      _quantity > _available
                  ? null
                  : _submit,
              child: _isSaving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Xác nhận xuất trả NCC'),
            ),
          ),
        ],
      ),
    );
  }
}
