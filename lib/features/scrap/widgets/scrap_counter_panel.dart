import 'dart:io';

import 'package:flutter/material.dart';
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

  /// The number the counter is offered: the broken units an F07 count found, clamped to the
  /// ceiling the server checks against. Zero when there is nothing to suggest.
  int get _auditBroken {
    final suggestion = _order.countHint?.damagedFromAudit ?? 0;
    final max = _order.maxCountable;
    return max != null && suggestion > max ? max : suggestion;
  }

  @override
  void initState() {
    super.initState();
    // The decline button follows the typed note, so it must rebuild as the note changes.
    _declineController.addListener(_onDeclineChanged);
    // The assign box is shown to the Owner and to the order's creator, so both need the list.
    if (AuthService.isOwner || _isCreator) _loadMembers();
    // Same starting number the creator gets: the broken units F07 found, only for the counter
    // who has not counted yet.
    if (_isAssigned && _myCount == null && _auditBroken > 0) {
      _countController.text = '$_auditBroken';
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
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;

    setState(() {
      _isCheckingScan = true;
      _scanError = null;
    });
    try {
      final scanned = await _lotsService.findLotItemByBarcode(code);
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
      setState(() => _scannedCode = code.trim());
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

      final accepted = <XFile>[];
      String? problem;
      for (final photo in picked.take(remaining)) {
        final bytes = await File(photo.path).readAsBytes();
        if (!hasSupportedImageSignature(bytes)) {
          problem = 'Ảnh không hợp lệ. Chỉ chấp nhận JPEG, PNG hoặc WebP.';
          continue;
        }
        if (bytes.length > maxScrapImageBytes) {
          problem = 'Ảnh lớn hơn 5 MB. Hãy chọn ảnh nhỏ hơn.';
          continue;
        }
        accepted.add(photo);
      }
      if (!mounted) return;
      setState(() {
        _photos.addAll(accepted);
        _error = accepted.isEmpty ? problem : null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Không mở được máy ảnh hoặc thư viện ảnh.');
    }
  }

  void _submitCount() {
    final qty = int.tryParse(_countController.text.trim());
    if (qty == null || qty < 0) {
      setState(() => _error = 'Số lượng đếm phải là số nguyên ≥ 0.');
      return;
    }
    final max = _order.maxCountable;
    if (max != null && qty > max) {
      setState(() => _error = 'Số đếm không được vượt quá số lượng hàng hiện có của lô (tối đa $max).');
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
        countedQty: qty,
        note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
        scannedBarcode: _scannedCode!,
        images: _photos.map((photo) => File(photo.path)).toList(),
      );
      _countController.clear();
      _noteController.clear();
      _photos.clear();
      _scannedCode = null;
    }, 'Đã gửi số đếm thứ hai.');
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final myCount = _myCount;
    final secondCount = order.counts.isEmpty ? null : order.counts.first;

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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _InfoTile(
                  title: 'Người lập phiếu',
                  lines: [
                    order.createdByUser?.fullName ?? '—',
                    if (AuthService.isOwner) 'Số đếm: ${order.scrapQty ?? '—'}',
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _InfoTile(
                  title: 'Người kiểm kê thứ hai',
                  lines: [
                    order.secondCounterUser?.fullName ?? 'Chưa giao',
                    'Trạng thái: ${_statusLabel(order.secondCounterStatus)}',
                    if (order.secondCounterNote != null && order.secondCounterNote!.isNotEmpty)
                      'Lý do từ chối: ${order.secondCounterNote}',
                    if (AuthService.isOwner && secondCount != null)
                      'Số đếm thứ hai: ${secondCount.countedQty}${secondCount.submittedAt == null ? ' (chưa gửi)' : ''}',
                    if (!AuthService.isOwner && myCount != null) 'Số của bạn: ${myCount.countedQty}',
                  ],
                ),
              ),
            ],
          ),
          if ((AuthService.isOwner || _isCreator) && _isPending && !_bothCounted) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(_pickId),
                    initialValue: _pickId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Gán người kiểm kê thứ hai'),
                    items: _members
                        // Same rule as the backend: an active employee, not the Owner,
                        // and neither the creator nor the person making the assignment.
                        .where((m) =>
                            m.isAssignable &&
                            m.userId != order.createdBy &&
                            m.userId != AuthService.userId)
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
                            'Đã giao việc đếm thứ hai, đang chờ người được giao xác nhận.',
                          );
                          // The assignment went through (no error), so the old pick no longer applies.
                          if (mounted && _error == null) setState(() => _pickId = null);
                        },
                  child: const Text('Gán'),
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
              maxLength: 500,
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
                  : 'Quét tem của lô để xác nhận đúng hàng trước khi gửi số đếm.',
              style: TextStyle(fontSize: 11.5, color: _scannedCode != null ? AppTheme.success : AppTheme.muted),
            ),
            if (_scanError != null) ...[
              const SizedBox(height: 4),
              Text(_scanError!, style: const TextStyle(fontSize: 11.5, color: AppTheme.danger)),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _countController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (value) {
                // The server caps the count at what the lot holds, so the box does too: typing
                // over the cap is clamped instead of failing after submit.
                final max = _order.maxCountable;
                final parsed = int.tryParse(value.trim());
                if (max != null && parsed != null && parsed > max) {
                  _countController.text = '$max';
                  _countController.selection = TextSelection.collapsed(offset: '$max'.length);
                }
                setState(() {});
              },
              decoration: InputDecoration(
                labelText: 'Số lượng hàng hủy bạn đếm được',
                hintText: _myCount == null
                    ? (_order.maxCountable == null ? null : 'Tối đa ${_order.maxCountable}')
                    : 'Lần trước: ${_myCount!.countedQty}',
              ),
            ),
            if (order.maxCountable != null) ...[
              const SizedBox(height: 4),
              Text(
                'Tối đa ${order.countHint?.maxSellable ?? order.maxCountable} đơn vị đang bán được.'
                '${order.countHint != null && order.countHint!.damagedPending > 0 ? ' Lô còn ${order.countHint!.damagedPending} đơn vị hàng lỗi chưa xử lý; phần dùng được vẫn nằm trên kệ.' : ''}'
                '${_auditBroken > 0 ? ' Đã điền sẵn $_auditBroken đơn vị hàng lỗi từ kiểm kê F07, bạn có thể sửa lại.' : ''}',
                style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _noteController,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
            ),
            const SizedBox(height: 4),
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
