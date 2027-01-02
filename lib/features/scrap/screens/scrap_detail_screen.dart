import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/core/widgets/image_viewer.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/lots/screens/lots_and_scrap_screen.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';
import 'package:abc_app/features/scrap/screens/scrap_dossier_screen.dart';
import 'package:abc_app/features/scrap/services/scrap_service.dart';
import 'package:abc_app/features/scrap/widgets/scrap_counter_panel.dart';

/// F08 — one scrap order with its evidence photos.
class ScrapDetailScreen extends StatefulWidget {
  const ScrapDetailScreen({super.key, required this.scrapOrderId});

  final String scrapOrderId;

  @override
  State<ScrapDetailScreen> createState() => _ScrapDetailScreenState();
}

class _ScrapDetailScreenState extends State<ScrapDetailScreen> with WidgetsBindingObserver {
  final _service = ScrapService();

  ScrapOrderDetail? _order;
  bool _isLoading = true;
  bool _isActing = false;
  bool _isEditing = false;
  bool _isCancelling = false;
  bool _showRejectNote = false;
  bool _showCancelNote = false;
  String? _error;
  String? _notice;
  /// The error of the reject / cancel forms, kept inside their own section.
  String? _reviewError;

  /// Whose count the Owner uses when the two counters disagree: CREATOR or SECOND_COUNTER.
  String? _countSource;

  ScrapCauseCode? _editCauseCode;
  RejectionReasonCode? _reasonCode;
  final _rejectNoteController = TextEditingController();
  final _cancelNoteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rejectNoteController.dispose();
    _cancelNoteController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The evidence photo links are signed for 5 minutes, so a resumed screen reloads them.
    if (state == AppLifecycleState.resumed && _order != null && !_isActing) _refreshQuietly();
  }

  /// Reloads without the full-screen spinner: the current order stays visible meanwhile.
  Future<void> _refreshQuietly() async {
    try {
      final order = await _service.getScrapOrder(widget.scrapOrderId);
      if (!mounted) return;
      setState(() => _order = order);
    } catch (_) {
      // A quiet refresh never replaces what is on screen with an error.
    }
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final order = await _service.getScrapOrder(widget.scrapOrderId);
      if (!mounted) return;
      setState(() => _order = order);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Reloads the order after an action from the counter panel and shows its message.
  Future<void> _loadWithMessage(String message) async {
    if (mounted) setState(() => _notice = message);
    await _load();
  }

  /// The second counter's number, once they sent it.
  ///
  /// The creator's count row is written first when the order is created, so the second counter's
  /// row must be picked by [ScrapOrderDetail.secondCounterUserId] rather than `counts.first`.
  /// Legacy rows without [ScrapOrderCount.counterUserId] fall back to the last submitted count.
  ScrapOrderCount? _secondCount(ScrapOrderDetail order) {
    final secondId = order.secondCounterUserId;
    if (secondId != null && secondId.isNotEmpty) {
      for (var i = order.counts.length - 1; i >= 0; i--) {
        if (order.counts[i].counterUserId == secondId) return order.counts[i];
      }
    }
    for (var i = order.counts.length - 1; i >= 0; i--) {
      if (order.counts[i].counterUserId.isEmpty && order.counts[i].submittedAt != null) {
        return order.counts[i];
      }
    }
    return null;
  }

  int _countTotal(ScrapOrderCount count) => count.countedQty + count.countedDamagedQty;

  bool _isConflict(ScrapOrderDetail order) => order.countAgreement == 'CONFLICT';

  bool _reclassifies(ScrapOrderDetail order) => order.scrapScope == ScrapScope.defectiveUnits;

  /// The number the Owner is about to approve: the chosen counter's one on a conflict.
  ///
  /// Null when the order carries no quantity at all: an approve would then destroy nothing while
  /// claiming a loss, so the button waits for a number.
  int? _chosenQty(ScrapOrderDetail order) {
    if (_isConflict(order) && _countSource == 'SECOND_COUNTER') {
      return _secondCount(order) == null ? order.scrapQty : _countTotal(_secondCount(order)!);
    }
    return order.scrapQty;
  }

  /// True once the second counter accepted the assignment and sent their number.
  bool _secondCountDone(ScrapOrderDetail order) =>
      order.secondCounterUserId != null &&
      order.secondCounterStatus == 'ACCEPTED' &&
      (order.countAgreement == 'AGREED' || order.countAgreement == 'CONFLICT');

  /// The approve button is only live when the order has what the server needs: a quantity,
  /// photos, an accepted second counter who has sent their number, and (on a conflict) the
  /// chosen number.
  bool _canApprove(ScrapOrderDetail order) =>
      _chosenQty(order) != null &&
      order.images.isNotEmpty &&
      _secondCountDone(order) &&
      (!_isConflict(order) || _countSource != null);

  /// Same gate as approve: the Owner decides only after the second counter has submitted.
  bool _canReject(ScrapOrderDetail order) =>
      order.secondCounterUserId != null &&
      order.secondCounterStatus == 'ACCEPTED' &&
      order.counts.any((count) => count.submittedAt != null);

  Future<void> _approve() async {
    final order = _order;
    if (order == null) return;
    if (!_canApprove(order)) return;

    final chosenQty = _chosenQty(order);
    if (chosenQty == null) return;
    final loss = order.unitCost * chosenQty;
    final second = _secondCount(order);
    final actionMessage = _reclassifies(order)
        ? 'Duyệt $chosenQty sản phẩm lỗi? Số này được chuyển sang hàng lỗi của lô và tiêu hủy ngay. '
            'Tổn thất ${formatMoney(loss)} được ghi nhận. '
        : 'Duyệt hủy $chosenQty sản phẩm? Tồn kho sẽ giảm và tổn thất '
            '${formatMoney(loss)} sẽ được ghi nhận. ';
    final conflictMessage = _isConflict(order)
        ? 'Hai người đếm lệch số (người lập phiếu: ${order.scrapQty ?? '—'}, người đếm thứ hai: '
            '${second == null ? '—' : _countTotal(second)}). Phiếu sẽ duyệt theo số của '
            '${_countSource == 'SECOND_COUNTER' ? 'người đếm thứ hai' : 'người lập phiếu'}. '
        : '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text('Duyệt hủy hàng', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        content: Text(
          '$actionMessage${conflictMessage}Thao tác này không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy', style: TextStyle(color: AppTheme.muted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            child: const Text('Duyệt'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isActing = true;
      _error = null;
    });
    try {
      final result = await _service.approveScrapOrder(
        widget.scrapOrderId,
        order.images.map((image) => image.id).toList(),
        countSource: _isConflict(order) ? _countSource : null,
      );
      await _load();
      if (!mounted) return;
      setState(() {
        _countSource = null;
        _notice = _reclassifies(order)
            ? 'Đã duyệt phiếu hủy. Số hàng đã chuyển sang hàng lỗi và tiêu hủy.'
            : 'Đã duyệt phiếu hủy. Tồn kho đã được cập nhật.'
                '${result.lotScrapped ? ' Lô hàng đã chuyển sang trạng thái đã hủy hàng.' : ''}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
      // A 409 usually means the photos changed: reload so the next attempt uses what is there.
      await _load();
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _reject() async {
    final order = _order;
    if (order == null || !_canReject(order)) return;
    final code = _reasonCode;
    if (code == null) {
      setState(() => _reviewError = 'Vui lòng chọn lý do từ chối.');
      return;
    }
    setState(() {
      _isActing = true;
      _reviewError = null;
    });
    try {
      await _service.rejectScrapOrder(
        widget.scrapOrderId,
        reasonCode: code,
        note: _rejectNoteController.text,
      );
      await _load();
      if (!mounted) return;
      setState(() => _notice = 'Đã từ chối phiếu hủy. Lô hàng vẫn đang được cách ly.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _reviewError = apiErrorMessage(e));
      // The order may have moved on (someone else acted), so the screen is reloaded to match it.
      await _load();
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _cancel() async {
    setState(() {
      _isActing = true;
      _reviewError = null;
    });
    try {
      await _service.cancelScrapOrder(widget.scrapOrderId, note: _cancelNoteController.text);
      await _load();
      if (!mounted) return;
      setState(() => _notice = 'Đã hủy phiếu. Lô hàng vẫn đang được cách ly.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _reviewError = apiErrorMessage(e));
      // The order may have moved on (someone else acted), so the screen is reloaded to match it.
      await _load();
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _saveEdit() async {
    if (_editCauseCode == null) {
      setState(() => _error = 'Vui lòng chọn nguyên nhân hủy hàng.');
      return;
    }
    setState(() {
      _isActing = true;
      _error = null;
    });
    try {
      await _service.updateScrapOrder(
        widget.scrapOrderId,
        causeCode: _editCauseCode,
      );
      await _load();
      if (!mounted) return;
      setState(() {
        _isEditing = false;
        _notice = 'Đã cập nhật phiếu hủy.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text('Xóa phiếu hủy', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        content: const Text(
          'Xóa phiếu hủy này cùng toàn bộ ảnh? Lô hàng vẫn được giữ ở trạng thái cách ly.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy', style: TextStyle(color: AppTheme.muted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isActing = true;
      _error = null;
    });
    try {
      await _service.deleteScrapOrder(widget.scrapOrderId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    // The same gate as the web page: without the lot-read permission the screen shows nothing.
    final canRead = AuthService.hasPermission(AppPermissions.lotRead);
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Row(
          children: [
            Expanded(child: Text(order?.scrapCode ?? 'Phiếu hủy hàng')),
            if (order != null) ...[
              const SizedBox(width: 8),
              StatusBadge(
                label: _statusBadgeLabel(order.status),
                color: _statusBadgeColor(order.status),
              ),
            ],
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          // The dossier can only be written for an approved order, so it is offered in the
          // header only then, the same gate as web.
          if (order != null && order.lotItemId != null && order.lotItemId!.isNotEmpty)
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => LotsAndScrapScreen(
                    initialTab: 0,
                    focusLotItemId: order.lotItemId,
                  ),
                ),
              ),
              icon: const Icon(Icons.inventory_2_outlined, size: 16),
              label: const Text('Xem lô hàng', style: TextStyle(fontSize: 12.5)),
            ),
          if (order != null && order.status == ScrapStatus.completed)
            TextButton.icon(
              onPressed: () => _openDossier(),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
              label: const Text('Hồ sơ', style: TextStyle(fontSize: 12.5)),
            ),
        ],
      ),
      body: SafeArea(
        child: !canRead
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: MessageBanner(
                  message: 'Bạn không có quyền xem thông tin lô hàng (inventory.lot.read).',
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
            : order == null
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: MessageBanner(
                      message: _error ?? 'Không tìm thấy phiếu hủy.',
                      isError: true,
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_error != null) MessageBanner(message: _error!, isError: true),
                      if (_notice != null) MessageBanner(message: _notice!),
                      _buildStatusBanner(order),
                      const SizedBox(height: 12),
                      _buildInfoCard(order),
                      const SizedBox(height: 12),
                      if (order.countHint != null ||
                          (order.counts.isNotEmpty) ||
                          order.createdByUser != null) ...[
                        const SizedBox(height: 12),
                        _buildCounterCards(order),
                      ],
                      const SizedBox(height: 12),
                      _buildDossierInfoCard(order),
                      const SizedBox(height: 12),
                      ScrapCounterPanel(order: order, onChanged: _loadWithMessage),
                      if (_canEdit(order)) ...[
                        const SizedBox(height: 12),
                        _buildEditActions(),
                      ],
                      if (_canReview(order)) ...[
                        const SizedBox(height: 12),
                        _buildReviewCard(order),
                      ],
                    ],
                  ),
      ),
    );
  }

  String _statusBadgeLabel(ScrapStatus status) {
    switch (status) {
      case ScrapStatus.pending:
        return 'Chờ duyệt';
      case ScrapStatus.completed:
        return 'Đã duyệt';
      case ScrapStatus.rejected:
        return 'Bị từ chối';
      case ScrapStatus.cancelled:
        return 'Đã hủy bỏ';
    }
  }

  Color _statusBadgeColor(ScrapStatus status) {
    switch (status) {
      case ScrapStatus.pending:
        return AppTheme.warning;
      case ScrapStatus.completed:
        return AppTheme.success;
      case ScrapStatus.rejected:
      case ScrapStatus.cancelled:
        return AppTheme.danger;
    }
  }

  bool _canEdit(ScrapOrderDetail order) {
    return order.status == ScrapStatus.pending &&
        AuthService.isStaff &&
        order.createdBy == AuthService.userId &&
        AuthService.hasPermission(AppPermissions.scrapCreate);
  }

  bool _canReview(ScrapOrderDetail order) {
    return order.status == ScrapStatus.pending &&
        AuthService.isOwner &&
        AuthService.hasPermission(AppPermissions.scrapApprove);
  }

  /// Whose count the Owner settled on when approving: the creator's, the second counter's, or
  /// both (they agreed).
  String _approvedSourceLabel(ScrapOrderDetail order) {
    switch (order.countSourceChosen) {
      case 'SECOND_COUNTER':
        return 'người đếm thứ hai';
      case 'CREATOR':
        return 'người lập phiếu';
      default:
        return 'hai số khớp nhau';
    }
  }

  Widget _buildStatusBanner(ScrapOrderDetail order) {
    switch (order.status) {
      case ScrapStatus.completed:
        return MessageBanner(
          message:
              'Đã duyệt ${order.approvedQty ?? '—'} sản phẩm theo số của ${_approvedSourceLabel(order)} bởi ${order.approvedByUser?.fullName ?? '—'} lúc ${formatDateTimeShort(order.approvedAt)}. '
              'Tổn thất ghi nhận: ${formatMoney(order.totalLossValue ?? 0)}.',
        );
      case ScrapStatus.rejected:
        final code = RejectionReasonCode.fromCode(order.rejectionReasonCode);
        return MessageBanner(
          isError: true,
          message:
              'Bị từ chối bởi ${order.rejectedByUser?.fullName ?? '—'} lúc ${formatDateTimeShort(order.rejectedAt)}. '
              'Lý do: ${code?.label ?? '—'}'
              '${order.rejectionNote == null || order.rejectionNote!.isEmpty ? '' : ' — ${order.rejectionNote}'}',
        );
      case ScrapStatus.cancelled:
        return MessageBanner(
          message:
              'Đã hủy bởi ${order.cancelledByUser?.fullName ?? '—'} lúc ${formatDateTimeShort(order.cancelledAt)}. '
              'Tồn kho không thay đổi và ${order.lotItemId == null ? 'sản phẩm' : 'lô hàng'} vẫn đang được cách ly.'
              '${order.cancelledNote == null || order.cancelledNote!.isEmpty ? '' : ' — ${order.cancelledNote}'}',
        );
      case ScrapStatus.pending:
        return MessageBanner(
          message: 'Đang chờ chủ cửa hàng xem ảnh bằng chứng và quyết định.',
        );
    }
  }

  Widget _buildInfoCard(ScrapOrderDetail order) {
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
          if (_isEditing) ...[
            DropdownButtonFormField<ScrapCauseCode>(
              initialValue: _editCauseCode,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Nguyên nhân hủy'),
              items: ScrapCauseCode.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(value.label, style: const TextStyle(fontSize: 14)),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _editCauseCode = value),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isActing ? null : _saveEdit,
                    child: const Text('Lưu'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isActing
                        ? null
                        : () => setState(() => _isEditing = false),
                    child: const Text('Hủy'),
                  ),
                ),
              ],
            ),
          ] else ...[
            _Row(label: 'Sản phẩm', value: '${order.variant.productName} (${order.variant.sku})'),
            // A product with no lot has no lot number and no expiry: the order was taken from the
            // quantity that was quarantined on the variant itself.
            if (order.lotItemId != null) ...[
              _Row(label: 'Số lô', value: order.lotItem?.lotNumber ?? '—'),
              // The expiry only matters to the industries that track it, as on web.
              if (order.businessIndustryType == 'COSMETICS')
                _Row(label: 'Hạn sử dụng', value: formatDay(order.lotItem?.expirationDate)),
            ] else
              const _Row(label: 'Cách ly', value: 'Sản phẩm không có lô — hủy từ số lượng đã cách ly'),
            // The order may cover the broken units of a lot that is still sellable, the good units
            // that are too old to keep, or the whole of an expired lot.
            if (order.scrapScope == ScrapScope.defectiveUnits)
              const _Row(label: 'Phạm vi hủy', value: 'Hủy hàng lỗi · phần còn lại của lô vẫn bán được')
            else if (order.scrapScope == ScrapScope.sellableUnits)
              const _Row(label: 'Phạm vi hủy', value: 'Hủy hàng tồn lâu ngày · phần còn lại của lô vẫn bán được'),
            _Row(
              label: 'Số lượng hủy',
              value: order.scrapQty == null ? 'Ẩn với người kiểm kê thứ hai' : '${order.scrapQty}',
            ),
            _Row(label: 'Nguồn tồn kho', value: order.scrapSource.label),
            _Row(label: 'Loại hàng hủy', value: _counterTileLabel(order)),
            // F10: the cost price is for the Owner (finance.read) only.
            if (AuthService.hasPermission(AppPermissions.financeRead))
              _Row(label: 'Giá vốn / sản phẩm', value: formatMoney(order.unitCost)),
            if (order.causeDetail != null && order.causeDetail!.isNotEmpty)
              _Row(label: 'Chi tiết hư hỏng', value: order.causeDetail!),
            // After approval: the settled number and whose count it came from.
            if (order.status == ScrapStatus.completed) ...[
              _Row(label: 'Số lượng đã duyệt', value: '${order.approvedQty ?? '—'}'),
              _Row(label: 'Duyệt theo số của', value: _approvedSourceLabel(order)),
              _Row(label: 'Người duyệt', value: order.approvedByUser?.fullName ?? '—'),
            ],
          ],
        ],
      ),
    );
  }

  /// Web shows it as its own card, apart from the order's own numbers.
  /// One card per counter, like F07's employee count card: the counted quantity for this
  /// order's mode, the reason and a button to view only that counter's evidence photos.
  String _counterTileLabel(ScrapOrderDetail order) {
    final hint = order.countHint;
    final fromAudit = order.fromAudit || (hint?.fromAudit ?? false) || (hint?.damagedFromAudit ?? 0) > 0;
    if (order.causeCode == ScrapCauseCode.expired) return 'Hết hạn';
    if (order.causeCode == ScrapCauseCode.oldStock) return 'Hàng tồn kho cũ';
    if (fromAudit) return 'Hàng hỏng từ kiểm kê';
    return 'Hàng hỏng';
  }

  bool _canSeeOtherEmployee(ScrapOrderDetail order) =>
      AuthService.isOwner || order.status == ScrapStatus.completed;

  Widget _buildCounterCards(ScrapOrderDetail order) {
    final canSeeOther = _canSeeOtherEmployee(order);
    final viewerId = AuthService.userId;
    final counts = order.counts
        .where((count) => canSeeOther || count.counterUserId == viewerId)
        .toList();
    final creator = order.createdByUser;
    final cards = <Widget>[];

    for (final count in counts) {
      final photos = order.images
          .where((image) => image.uploadedBy == count.counterUserId)
          .toList();
      cards.add(_CounterCard(
        name: count.counterUser?.fullName ?? 'Người kiểm kê',
        submittedAt: count.submittedAt,
        value: count.countedQty + count.countedDamagedQty,
        countLabel: count.counterUserId == order.createdBy
            ? 'Số đếm của người thứ nhất'
            : 'Số đếm của người thứ hai',
        note: count.counterUserId == order.createdBy && (count.note == null || count.note!.isEmpty)
            ? order.causeDetail
            : count.note,
        creatorQty: count.counterUserId == order.createdBy ? order.scrapQty : null,
        photos: photos,
        onImageError: _refreshQuietly,
      ));
    }

    // The creator has no submitted count row until they send one, so show their original number,
    // reason and photos as a card of their own when no count row exists for them yet.
    if (canSeeOther &&
        !counts.any((count) => count.counterUserId == order.createdBy) &&
        creator != null) {
      cards.add(_CounterCard(
        name: creator.fullName,
        submittedAt: order.createdAt,
        value: order.scrapQty ?? 0,
        countLabel: 'Số đếm của người thứ nhất',
        note: order.causeDetail,
        photos: order.images.where((image) => image.uploadedBy == creator.id).toList(),
        onImageError: _refreshQuietly,
      ));
    }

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
            'Hai người kiểm kê độc lập',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primary),
          ),
          if (cards.isEmpty) ...[
            const SizedBox(height: 8),
            const Text('Chưa có số đếm nào được gửi.', style: TextStyle(fontSize: 12, color: AppTheme.muted)),
          ] else ...[
            const SizedBox(height: 10),
            ...cards,
          ],
        ],
      ),
    );
  }

  /// The disposal dossier: the cause of the loss, how the goods are destroyed and the council.
  Widget _buildDossierInfoCard(ScrapOrderDetail order) {
    final canSeeOther = _canSeeOtherEmployee(order);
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
            'Hồ sơ tiêu hủy',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primary),
          ),
          const SizedBox(height: 6),
          _Row(label: 'Nguyên nhân', value: order.causeCode?.label ?? 'Chưa ghi nhận'),
          _Row(
            label: 'Phương thức tiêu hủy',
            value: order.disposalMethod?.label ?? 'Chưa ghi nhận',
          ),
          // The council is written when the Owner approves the order.
          _Row(label: 'Thành viên hội đồng', value: order.witnessNames ?? 'Chưa ghi nhận'),
          _Row(
            label: 'Tạo bởi',
            value: '${canSeeOther || order.createdBy == AuthService.userId ? (order.createdByUser?.fullName ?? '—') : '—'} • ${formatDateTimeShort(order.createdAt)}',
          ),
        ],
      ),
    );
  }

  /// Opens the disposal dossier of this order and reloads afterwards, since the dossier screen
  /// may record the disposal day.
  Future<void> _openDossier() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScrapDossierScreen(scrapOrderId: widget.scrapOrderId),
      ),
    );
    await _load();
  }

  Widget _buildEditActions() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _isActing
                ? null
                : () => setState(() {
                      _editCauseCode = _order!.causeCode;
                      _isEditing = true;
                    }),
            child: const Text('Sửa phiếu'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton(
            onPressed: _isActing ? null : _delete,
            style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
            child: const Text('Xóa phiếu'),
          ),
        ),
      ],
    );
  }

  Widget _buildReviewCard(ScrapOrderDetail order) {
    final noPhotos = order.images.isEmpty;
    final noSecondCounter = order.secondCounterUserId == null;
    final isConflict = _isConflict(order);
    final second = _secondCount(order);
    final chosenQty = _chosenQty(order);
    final loss = order.unitCost * (chosenQty ?? 0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.successBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.success.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Duyệt phiếu hủy',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.primary),
          ),
          const SizedBox(height: 4),
          Text(
            'Xem kỹ các ảnh bằng chứng trước khi quyết định. Số lượng hủy: ${chosenQty ?? '—'} • '
            'Tổn thất dự kiến: ${formatMoney(loss)}.',
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          if (chosenQty == null) ...[
            const SizedBox(height: 8),
            const MessageBanner(
              message: 'Chưa có số lượng để duyệt. Vui lòng tải lại phiếu và kiểm tra số đếm.',
            ),
          ],
          if (order.scannedBarcode != null && order.scannedBarcode!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Tem đã quét: ${order.scannedBarcode}',
              style: const TextStyle(fontSize: 12, color: AppTheme.muted),
            ),
          ],
          if (_reviewError != null) ...[
            const SizedBox(height: 8),
            MessageBanner(message: _reviewError!, isError: true),
          ],
          if (noPhotos) ...[
            const SizedBox(height: 8),
            const MessageBanner(message: 'Phiếu này chưa có ảnh bằng chứng.'),
          ],
          if (noSecondCounter) ...[
            const SizedBox(height: 8),
            const MessageBanner(
              message: 'Phiếu chưa có người kiểm kê thứ hai. Hãy gán người đếm ở khung trên và chờ họ gửi số đếm.',
            ),
          ],
          if (!noSecondCounter && !_secondCountDone(order)) ...[
            const SizedBox(height: 8),
            const MessageBanner(
              message: 'Người kiểm kê thứ hai chưa gửi số đếm. Hãy chờ họ hoàn tất hoặc gán người khác.',
            ),
          ],
          if (isConflict) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.danger.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.danger.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Hai người đếm lệch số. Chọn số dùng để duyệt, hoặc từ chối phiếu.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.danger),
                  ),
                  const SizedBox(height: 4),
                  RadioGroup<String>(
                    groupValue: _countSource,
                    onChanged: (value) {
                      if (!_isActing) setState(() => _countSource = value);
                    },
                    child: Column(children: [
                      RadioListTile<String>(
                        value: 'CREATOR',
                        enabled: !_isActing,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('Số của người lập phiếu: ${order.scrapQty ?? '—'}', style: const TextStyle(fontSize: 12.5)),
                      ),
                      RadioListTile<String>(
                        value: 'SECOND_COUNTER',
                        enabled: !_isActing,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Số của người đếm thứ hai: ${second == null ? '—' : _countTotal(second)}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ]),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: _isActing || !_canApprove(order) ? null : _approve,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.success,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  child: const Text('Duyệt hủy hàng', style: TextStyle(fontSize: 12.5)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppTheme.border),
          const SizedBox(height: 10),
          DropdownButtonFormField<RejectionReasonCode>(
            initialValue: _reasonCode,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Lý do từ chối'),
            items: RejectionReasonCode.values
                .map(
                  (code) => DropdownMenuItem(
                    value: code,
                    child: Text(code.label, style: const TextStyle(fontSize: 13.5)),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() => _reasonCode = value),
          ),
          const SizedBox(height: 10),
          if (!_showRejectNote)
            OutlinedButton.icon(
              onPressed: () => setState(() => _showRejectNote = true),
              icon: const Icon(Icons.note_add_rounded, size: 18),
              label: const Text('Thêm ghi chú'),
            )
          else ...[
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Ghi chú (không bắt buộc)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() {
                    _rejectNoteController.clear();
                    _showRejectNote = false;
                  }),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            TextField(
              controller: _rejectNoteController,
              maxLines: 2,
              maxLength: 100,
              style: const TextStyle(fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'Lý do từ chối bổ sung (nếu có)',
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isActing || !_canReject(order) ? null : _reject,
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
                  child: const Text('Từ chối', style: TextStyle(fontSize: 12.5)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: _isActing
                      ? null
                      : () => setState(() => _isCancelling = !_isCancelling),
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
                  child: const Text('Hủy phiếu', style: TextStyle(fontSize: 12.5)),
                ),
              ),
            ],
          ),
          // Cancelling closes the order without a decision, so the note explains why. The note
          // was collected but never rendered, so the server always received an empty one.
          if (_isCancelling) ...[
            const SizedBox(height: 10),
            if (!_showCancelNote)
              OutlinedButton.icon(
                onPressed: () => setState(() => _showCancelNote = true),
                icon: const Icon(Icons.note_add_rounded, size: 18),
                label: const Text('Thêm ghi chú'),
              )
            else ...[
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Ghi chú (không bắt buộc, tối đa 100 ký tự)',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() {
                      _cancelNoteController.clear();
                      _showCancelNote = false;
                    }),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              TextField(
                controller: _cancelNoteController,
                maxLines: 3,
                maxLength: 100,
                style: const TextStyle(fontSize: 14),
                decoration: const InputDecoration(
                  hintText: 'Lý do hủy phiếu (nếu có)',
                ),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isActing ? null : _cancel,
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
                child: const Text('Xác nhận hủy phiếu'),
              ),
            ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Từ chối là quyết độc. Lô hàng vẫn đang cách ly và không thể tạo phiếu hủy mới cho lô này.',
            style: TextStyle(fontSize: 11, color: AppTheme.muted),
          ),
        ],
      ),
    );
  }
}

class _CounterCard extends StatelessWidget {
  const _CounterCard({
    required this.name,
    required this.submittedAt,
    required this.value,
    required this.countLabel,
    required this.note,
    required this.photos,
    this.creatorQty,
    this.onImageError,
  });

  final String name;
  final DateTime? submittedAt;
  final int value;
  final String countLabel;
  final String? note;
  final List<ScrapImage> photos;
  final int? creatorQty;
  final VoidCallback? onImageError;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                  ),
                ),
                Text(
                  submittedAt == null ? 'Chưa nộp' : 'Đã nộp ${formatDateTimeShort(submittedAt)}',
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                ),
              ],
            ),
            if (creatorQty != null) ...[
              const SizedBox(height: 4),
              Text(
                'Số đếm của người thứ nhất: $creatorQty',
                style: const TextStyle(fontSize: 11, color: AppTheme.muted),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _MiniStat(label: countLabel, value: '$value')),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Lý do: ${note == null || note!.isEmpty ? '—' : note}',
              style: const TextStyle(fontSize: 11, color: AppTheme.primary),
            ),
            if (photos.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => ImageViewer.show(
                    context,
                    images: photos
                        .map(
                          (image) => ViewerImage(
                            id: image.id,
                            url: image.url,
                            caption: '${image.uploadedByName} · ${formatDateTimeShort(image.createdAt)}',
                          ),
                        )
                        .toList(),
                    index: 0,
                    onImageError: onImageError,
                  ),
                  icon: const Icon(Icons.visibility_outlined, size: 15),
                  label: Text('Xem ảnh (${photos.length})'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 9.5, color: AppTheme.muted),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
          ),
        ],
      ),
    );
  }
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
            width: 120,
            child: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.primary),
            ),
          ),
        ],
      ),
    );
  }
}
