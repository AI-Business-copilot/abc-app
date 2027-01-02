import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/audits/models/audit_models.dart' show StaffMember;
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';
import 'package:abc_app/features/products/screens/barcode_scanner_screen.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';
import 'package:abc_app/features/scrap/services/lot_label_qr.dart';
import 'package:abc_app/features/scrap/services/scrap_service.dart';
import 'package:abc_app/features/scrap/services/scrap_upload_service.dart';

/// The two-person counting of a scrap order (F08).
///
/// The Owner hands the order to a second employee, who accepts or declines it. The counter
/// scans the lot label, counts the goods independently and sends photos with the number. The
/// counting is blind: the second counter never sees the creator's number.
class ScrapCounterPanel extends StatefulWidget {
  const ScrapCounterPanel({super.key, required this.order, required this.onChanged});

  final ScrapOrderDetail order;

  /// Called after every successful action so the detail screen can reload the order.
  final Future<void> Function(String message) onChanged;

  @override
  State<ScrapCounterPanel> createState() => _ScrapCounterPanelState();
}

class _ScrapCounterPanelState extends State<ScrapCounterPanel> {
  final _service = ScrapService();
  final _uploadService = ScrapUploadService();
  final _lotsService = LotsService();
  final _picker = ImagePicker();

  bool _busy = false;
  String? _error;

  final _countController = TextEditingController();
  final _noteController = TextEditingController();
  bool _showNote = false;
  final _declineController = TextEditingController();
  final List<XFile> _photos = [];

  List<StaffMember> _members = const [];
  bool _membersLoading = false;
  String? _membersError;
  String? _pickId;
  bool _showDecline = false;

  /// The code of the label the counter scanned, once it matched this order's lot.
  String? _scannedCode;
  String? _scanError;
  bool _isCheckingScan = false;

  ScrapOrderDetail get _order => widget.order;

  bool get _isPending => _order.status == ScrapStatus.pending;
  bool get _isCreator => _order.createdBy == AuthService.userId;
  bool get _isAssigned => _order.secondCounterUserId == AuthService.userId;

  ScrapOrderCount? get _myCount {
    for (final count in _order.counts) {
      if (count.counterUserId == AuthService.userId) return count;
    }
    return null;
  }

  bool get _canCreate => AuthService.hasPermission(AppPermissions.scrapCreate);

  /// The second counter's own submitted row, not the creator's row that was written first.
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

  bool get _bothCounted =>
      _order.countAgreement == 'AGREED' || _order.countAgreement == 'CONFLICT';

  bool get _canCount =>
      _isPending &&
      AuthService.isStaff &&
      _canCreate &&
      _isAssigned &&
      _order.secondCounterStatus == 'ACCEPTED' &&
      _myCount?.submittedAt == null;

  bool get _canRespond =>
      _isPending && AuthService.isStaff && _isAssigned && _order.secondCounterStatus == 'PENDING';

  /// The second counter counts the order's source: audit-broken units or sellable shelf units.
  /// The source is stored on the order, so a sellable order with a few audit units in the lot
  /// still counts the shelf.
  int? get _countMax {
    final hint = _order.countHint;
    if (hint == null) return _order.maxCountable;
    return hint.fromAudit ? hint.damagedFromAudit : hint.maxSellable;
  }

  bool get _fromAudit => _order.fromAudit || (_order.countHint?.fromAudit ?? false);

  /// Only an audit pool can suggest a real number. Otherwise the counter is hinted 1, even when
  /// the shelf holds more, because the number is their own count.
  int get _suggestedCount {
    if (!_fromAudit) return 1;
    final max = _countMax;
    return max == null ? 1 : (max < 1 ? 1 : max);
  }

  @override
  void initState() {
    super.initState();
    // The decline button follows the typed note, so it must rebuild as the note changes.
    _declineController.addListener(_onDeclineChanged);
    // The assign box is shown to the Owner and to the order's creator, so both need the list.
    if (AuthService.isOwner || _isCreator) _loadMembers();
    // The second count is blind: only the starting hint comes from the lot's own pools, and the
    // counter types their own number, capped at what the lot holds.
    if (_isAssigned && _myCount == null) {
      _countController.text = '$_suggestedCount';
    }
  }

  void _onDeclineChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _declineController.removeListener(_onDeclineChanged);
    _countController.dispose();
    _noteController.dispose();
    _declineController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    setState(() {
      _membersLoading = true;
      _membersError = null;
    });
    try {
      final members = await _service.getMembers();
      if (!mounted) return;
      setState(() => _members = members);
    } catch (e) {
      // Shown next to the assign box: otherwise the empty dropdown looks like "no employees".
      if (mounted) setState(() => _membersError = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _membersLoading = false);
    }
  }

  Future<void> _run(Future<void> Function() action, String ok) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      await widget.onChanged(ok);
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scanLotLabel() async {
    final source = await showLotLabelSourceSheet(context);
    if (source == null || !mounted) return;

    String? code;
    if (source == LotLabelSource.camera) {
      code = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
      );
    } else {
      try {
        code = await pickLotLabelQrFromGallery();
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _scannedCode = null;
          _scanError = apiErrorMessage(e);
        });
        return;
      }
    }
    if (code == null || code.trim().isEmpty || !mounted) return;
    final scannedCode = code.trim();

    setState(() {
      _isCheckingScan = true;
      _scanError = null;
    });
    try {
      final scanned = await _lotsService.findLotItemByBarcode(scannedCode);
      if (!mounted) return;
      if (scanned == null) {
        setState(() {
          _scannedCode = null;
          _scanError = 'Không tìm thấy lô hàng với mã tem này.';
        });
        return;
      }
      if (scanned.lotItemId != _order.lotItemId) {
        setState(() {
          _scannedCode = null;
          _scanError =
              'Tem này thuộc lô ${scanned.lotNumber} (${scanned.sku}), không phải lô của phiếu hủy. Vui lòng quét đúng tem.';
        });
        return;
      }
      setState(() => _scannedCode = scannedCode);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scannedCode = null;
        _scanError = apiErrorMessage(e);
      });
    } finally {
      if (mounted) setState(() => _isCheckingScan = false);
    }
  }

  Future<void> _addPhoto() async {
    try {
      // The web app accepts several files at once from the library; the camera stays available.
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Chụp ảnh'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Chọn từ thư viện'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null || !mounted) return;

      final remaining = maxScrapImages - _photos.length;
      final List<XFile> picked;
      if (source == ImageSource.gallery) {
        picked = await _picker.pickMultiImage(imageQuality: 85, maxWidth: 1600, limit: remaining);
      } else {
        final shot = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
          maxWidth: 1600,
        );
        picked = shot == null ? const <XFile>[] : [shot];
      }
      if (picked.isEmpty || !mounted) return;

      // One bad file refuses the whole pick, so a count never carries a half-accepted batch.
      String? problem;
      for (final photo in picked.take(remaining)) {
        final bytes = await File(photo.path).readAsBytes();
        if (!hasSupportedImageSignature(bytes)) {
          problem = 'Ảnh không hợp lệ. Chỉ chấp nhận JPEG, PNG hoặc WebP.';
          break;
        }
        if (bytes.length > maxScrapImageBytes) {
          problem = 'Ảnh lớn hơn 5 MB. Hãy chọn ảnh nhỏ hơn.';
          break;
        }
      }
      if (!mounted) return;
      if (problem != null) {
        setState(() => _error = problem);
        return;
      }
      setState(() {
        _photos.addAll(picked.take(remaining));
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Không mở được máy ảnh hoặc thư viện ảnh.');
    }
  }

  void _submitCount() {
    // Same order as web: the number (integer, then the lot's cap), the photos, the scanned label.
    final qty = int.tryParse(_countController.text.trim());
    if (qty == null || qty < 1) {
      setState(() => _error = 'Số lượng đếm phải là số nguyên từ 1 trở lên.');
      return;
    }
    final max = _countMax;
    if (max != null && qty > max) {
      setState(() => _error = 'Số đếm không được vượt quá $max đơn vị ${_fromAudit ? 'hàng lỗi từ kiểm kê' : 'hàng đang bán được'}.');
      return;
    }
    if (_photos.isEmpty) {
      setState(() => _error = 'Vui lòng thêm ít nhất một ảnh bằng chứng khi gửi số đếm.');
      return;
    }
    if (_scannedCode == null) {
      setState(() => _error = 'Vui lòng quét tem của lô trước khi gửi số đếm.');
      return;
    }
    _run(() async {
      await _uploadService.recordScrapCount(
        _order.id,
        countedQty: _fromAudit ? 0 : qty,
        countedDamagedQty: _fromAudit ? qty : 0,
        note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
        scannedBarcode: _scannedCode!,
        images: _photos.map((photo) => File(photo.path)).toList(),
      );
      _countController.clear();
      _noteController.clear();
      _showNote = false;
      _photos.clear();
      _scannedCode = null;
    }, 'Đã gửi số đếm thứ hai.');
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final myCount = _myCount;
    final secondCount = _secondCount(order);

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
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Hai người kiểm kê độc lập',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.primary),
                ),
              ),
              // The agreement compares the two numbers, so only the Owner may see it.
              if (AuthService.isOwner && order.countAgreement != null)
                StatusBadge(
                  label: _agreementLabel(order.countAgreement!),
                  color: AppTheme.primary,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_error != null) ...[
            MessageBanner(message: _error!, isError: true),
            const SizedBox(height: 10),
          ],
          Builder(
            builder: (context) {
              final hideOther = !AuthService.isOwner && order.status != ScrapStatus.completed;
              final hideCreator = hideOther && order.createdBy != AuthService.userId;
              final hideSecond = hideOther && order.secondCounterUserId != AuthService.userId;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _InfoTile(
                      title: 'Người lập phiếu',
                      lines: [
                        hideCreator ? '—' : (order.createdByUser?.fullName ?? '—'),
                        if (AuthService.isOwner)
                          'Số đếm của người thứ nhất: ${order.scrapQty ?? '—'}',
                        if (!AuthService.isOwner && _isCreator && myCount != null)
                          'Số của bạn: ${myCount.countedQty + myCount.countedDamagedQty}',
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _InfoTile(
                      title: 'Người kiểm kê thứ hai',
                      lines: [
                        hideSecond ? '—' : (order.secondCounterUser?.fullName ?? 'Chưa giao'),
                        if (!hideSecond) 'Trạng thái: ${_statusLabel(order.secondCounterStatus)}',
                        if (!hideSecond && order.secondCounterNote != null && order.secondCounterNote!.isNotEmpty)
                          'Lý do từ chối: ${order.secondCounterNote}',
                        if (AuthService.isOwner) ...[
                          'Số đếm của người thứ hai: ${secondCount == null || secondCount.submittedAt == null ? '— (chưa gửi)' : (secondCount.countedQty + secondCount.countedDamagedQty)}',
                        ],
                        if (!AuthService.isOwner && !_isCreator && myCount != null) 'Số của bạn: ${myCount.countedQty + myCount.countedDamagedQty}',
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if ((AuthService.isOwner || _isCreator) &&
              _isPending &&
              !_bothCounted &&
              (AuthService.isOwner
                  ? (_order.secondCounterUserId == null || _order.secondCounterStatus == 'PENDING')
                  : _order.secondCounterUserId == null)) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(_pickId),
                    initialValue: _pickId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: _order.secondCounterUserId != null
                          ? 'Gán lại người kiểm kê thứ hai'
                          : 'Gán người đếm thứ hai',
                    ),
                    items: _members
                        // Same rule as the backend: an active employee, not the Owner,
                        // not the creator, not the person making the assignment, and
                        // not the current second counter.
                        .where((m) =>
                            m.isAssignable &&
                            m.userId != order.createdBy &&
                            m.userId != AuthService.userId &&
                            m.userId != _order.secondCounterUserId)
                        .map((m) => DropdownMenuItem(value: m.userId, child: Text('${m.fullName} (${m.email})', overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: _busy || _membersLoading ? null : (value) => setState(() => _pickId = value),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy || _pickId == null
                      ? null
                      : () async {
                          await _run(
                            () => _service.assignSecondCounter(order.id, _pickId!),
                            _order.secondCounterUserId != null
                                ? 'Đã giao việc đếm thứ hai cho người khác, đang chờ xác nhận.'
                                : 'Đã giao việc đếm thứ hai, đang chờ người được giao xác nhận.',
                          );
                          // The assignment went through (no error), so the old pick no longer applies.
                          if (mounted && _error == null) setState(() => _pickId = null);
                        },
                  child: Text(_order.secondCounterUserId != null ? 'Gán lại' : 'Gán'),
                ),
              ],
            ),
            if (_membersError != null) ...[
              const SizedBox(height: 4),
              Text(
                'Không tải được danh sách nhân viên: $_membersError',
                style: const TextStyle(fontSize: 11.5, color: AppTheme.danger),
              ),
            ],
          ],
          if (_canRespond && !_showDecline) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() => _service.respondSecondCounter(order.id, accept: true), 'Đã nhận việc đếm thứ hai.'),
                  child: const Text('Nhận việc'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy ? null : () => setState(() => _showDecline = true),
                  child: const Text('Từ chối'),
                ),
              ],
            ),
          ],
          if (_canRespond && _showDecline) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _declineController,
              maxLength: 100,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Lý do từ chối'),
            ),
            Row(
              children: [
                ElevatedButton(
                  onPressed: _busy || _declineController.text.trim().isEmpty
                      ? null
                      : () => _run(
                            () => _service.respondSecondCounter(order.id, accept: false, note: _declineController.text.trim()),
                            'Đã từ chối việc đếm thứ hai.',
                          ),
                  child: const Text('Từ chối việc'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy ? null : () => setState(() => _showDecline = false),
                  child: const Text('Quay lại'),
                ),
              ],
            ),
          ],
          if (!_canCount && myCount?.submittedAt != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Đã gửi số đếm - không thể đếm lại hay thêm ảnh. Chủ cửa hàng chỉ có thể giao lại việc đếm cho người khác.',
                style: TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
            ),
          ],
          if (_canCount) ...[
            const SizedBox(height: 12),
            // The scan comes first: the counter must stand in front of the lot of this order.
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tem của lô *',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy || _isCheckingScan ? null : _scanLotLabel,
                  icon: _isCheckingScan
                      ? const SizedBox(height: 14, width: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: Text(_scannedCode == null ? 'Quét tem lot' : 'Quét lại'),
                ),
              ],
            ),
            Text(
              _scannedCode != null
                  ? 'Đã quét đúng tem: $_scannedCode'
                  : 'Quét tem của lô hoặc chọn ảnh tem từ thư viện để xác nhận đúng hàng trước khi gửi số đếm.',
              style: TextStyle(fontSize: 11.5, color: _scannedCode != null ? AppTheme.success : AppTheme.muted),
            ),
            if (_scanError != null) ...[
              const SizedBox(height: 4),
              Text(_scanError!, style: const TextStyle(fontSize: 11.5, color: AppTheme.danger)),
            ],
            const SizedBox(height: 10),
            Text.rich(
              TextSpan(
                text: 'Loại hàng hủy: ',
                style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                children: [
                  TextSpan(
                    text: scrapStockTypeLabel(_order),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _countController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (value) {
                // The server caps the count at what the lot holds, so the box does too: typing
                // over the cap is clamped instead of failing after submit.
                final max = _countMax;
                final parsed = int.tryParse(value.trim());
                if (max != null && parsed != null && parsed > max) {
                  _countController.text = '$max';
                  _countController.selection = TextSelection.collapsed(offset: '$max'.length);
                }
                setState(() {});
              },
              decoration: InputDecoration(
                labelText: _fromAudit
                    ? 'Số hàng lỗi từ kiểm kê bạn đếm được'
                    : 'Số hàng đang bán được bạn đếm được',
                hintText: _countMax == null ? null : 'Tối đa $_countMax',
              ),
            ),
            if (_countMax != null) ...[
              const SizedBox(height: 4),
              Text(
                _fromAudit
                    ? 'Chỉ đếm hàng lỗi từ kiểm kê trong lô này (tối đa $_countMax). Không trừ vào ${_order.countHint?.maxSellable ?? 0} hàng đang bán được.'
                    : 'Chỉ đếm hàng đang bán được (tối đa $_countMax).${(_order.countHint?.damagedFromAudit ?? 0) > 0 ? ' Lô còn ${_order.countHint!.damagedFromAudit} hàng lỗi từ kiểm kê, nếu muốn hủy thì lập phiếu riêng.' : ''}',
                style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
              ),
            ],
            const SizedBox(height: 8),
            if (!_showNote)
              OutlinedButton.icon(
                onPressed: () => setState(() => _showNote = true),
                icon: const Icon(Icons.note_add_rounded, size: 18),
                label: const Text('Thêm ghi chú'),
              )
            else ...[
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Ghi chú',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() {
                      _noteController.clear();
                      _showNote = false;
                    }),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              TextField(
                controller: _noteController,
                maxLength: 100,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Ghi chú về số lượng hoặc tình trạng hàng',
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Ảnh bằng chứng *',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                  ),
                ),
                Text(
                  '${_photos.length}/$maxScrapImages ảnh',
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                ),
              ],
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: _photos.length >= maxScrapImages ? null : _addPhoto,
              icon: const Icon(Icons.add_a_photo_rounded, size: 18),
              label: const Text('Thêm ảnh'),
            ),
            if (_photos.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 70,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _photos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) => Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(File(_photos[index].path), width: 70, height: 70, fit: BoxFit.cover),
                      ),
                      Positioned(
                        top: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: _busy ? null : () => setState(() => _photos.removeAt(index)),
                          child: const CircleAvatar(
                            radius: 10,
                            backgroundColor: Colors.black54,
                            child: Icon(Icons.close_rounded, size: 12, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: _busy ||
                      _scannedCode == null ||
                      _photos.isEmpty ||
                      _countController.text.trim().isEmpty
                  ? null
                  : _submitCount,
              child: _busy
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Gửi số đếm'),
            ),
            const SizedBox(height: 6),
            const Text(
              'Bạn không thấy số đếm của người lập phiếu. Số đếm chỉ gửi được một lần: sau khi gửi không thể sửa số hay thêm ảnh.',
              style: TextStyle(fontSize: 11, color: AppTheme.muted),
            ),
          ],
        ],
      ),
    );
  }

  /// The stock type this order is scrapping, shared with the Owner's detail view.
  String scrapStockTypeLabel(ScrapOrderDetail order) {
    final hint = order.countHint;
    final fromAudit = order.fromAudit || (hint?.fromAudit ?? false) || (hint?.damagedFromAudit ?? 0) > 0;
    if (order.causeCode == ScrapCauseCode.expired) return 'Hết hạn';
    if (order.causeCode == ScrapCauseCode.oldStock) return 'Hàng tồn kho cũ';
    if (fromAudit) return 'Hàng hỏng từ kiểm kê';
    return 'Hàng hỏng';
  }

  String _statusLabel(String? status) {
    switch (status) {
      case 'ACCEPTED':
        return 'Đã nhận việc';
      case 'DECLINED':
        return 'Đã từ chối';
      default:
        return 'Chờ nhận việc';
    }
  }

  String _agreementLabel(String agreement) {
    switch (agreement) {
      case 'SINGLE':
        return 'Chưa có người đếm thứ hai';
      case 'NOT_STARTED':
        return 'Chưa đếm';
      case 'PENDING':
        return 'Đang chờ số đếm thứ hai';
      case 'AGREED':
        return 'Hai số khớp nhau';
      case 'CONFLICT':
        return 'Hai số lệch nhau';
      default:
        return agreement;
    }
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.muted)),
          const SizedBox(height: 2),
          for (final line in lines)
            Text(line, style: const TextStyle(fontSize: 12.5, color: Color(0xFF0F172A))),
        ],
      ),
    );
  }
}
