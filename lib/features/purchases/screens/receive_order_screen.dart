import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/collapsible_note_field.dart';
import '../../../core/widgets/mobile_commerce_controls.dart';
import '../../auth/services/auth_service.dart';
import '../../commerce/models/commerce_models.dart';
import '../../commerce/support/commerce_actions.dart';
import '../../commerce/support/commerce_formatters.dart';
import '../../commerce/support/commerce_navigation.dart';
import '../../commerce/support/commerce_permissions.dart';
import '../../commerce/widgets/actual_time_field.dart';
import '../../commerce/widgets/commerce_display.dart';
import '../../commerce/widgets/commerce_fields.dart';
import '../../commerce/widgets/commerce_scanner_screen.dart';
import '../../commerce/widgets/shift_panel.dart';
import '../models/receipt_evidence_photo.dart';
import '../services/purchases_service.dart';
import '../services/receipt_photo_source.dart';
import '../widgets/receipt_photos.dart';
import 'purchase_receipt_detail_screen.dart';

class ReceiveOrderScreen extends StatefulWidget {
  const ReceiveOrderScreen({super.key, required this.api, required this.order, this.photoSource});
  final PurchasesService api;
  final Json order;
  final ReceiptPhotoSource? photoSource;
  @override
  State<ReceiveOrderScreen> createState() => _ReceiveOrderScreenState();
}

class _ReceiveRow {
  _ReceiveRow(this.item)
    : qty = TextEditingController(text: '0'),
      price = TextEditingController(text: textOf(item['unitPrice']));
  final Json item;
  final TextEditingController qty, price,
      lot = TextEditingController(),
      expiry = TextEditingController(),
      manufacturing = TextEditingController();

  void dispose() {
    for (final controller in [qty, price, lot, expiry, manufacturing]) {
      controller.dispose();
    }
  }

  ReceiveLine get input => ReceiveLine(
    poItemId: textOf(item['id']), qty: qty.text, price: price.text,
    lot: lot.text, expiration: expiry.text, manufacturing: manufacturing.text,
  );
}

class _ReceiveOrderScreenState extends State<ReceiveOrderScreen> with CommerceActions {
  final _code = TextEditingController(text: documentCode('PR')),
      _paid = TextEditingController(text: '0'),
      _delivery = TextEditingController(),
      _note = TextEditingController();
  DateTime _receivedAt = DateTime.now();
  final List<_ReceiveRow> _lines = [];
  final List<ReceiptEvidencePhoto> _photos = [];
  late final _photoSource = widget.photoSource ?? ReceiptPhotoSource();
  Json? _draft;
  String? _lastScannedId;
  bool _uncertain = false, _scanning = false;

  bool get _locked => busy || _uncertain || _scanning;
  List<Json> get _outstanding => records(widget.order['purchaseOrderItems'])
      .where((item) => (item['remainingQty'] as num) > 0).toList();
  int get _expected => _outstanding.fold(0, (sum, item) => sum + (item['remainingQty'] as num).toInt());
  int get _counted => _lines.fold(0, (sum, row) => sum + (int.tryParse(row.qty.text) ?? 0));
  int get _countedSku => _lines.where((row) => (int.tryParse(row.qty.text) ?? 0) > 0)
      .map((row) => textOf(row.item['id'])).toSet().length;

  String? get _blockedMessage {
    if (!canPurchaseWrite) return 'Bạn cần quyền nhận hàng và xem chứng từ mua.';
    if (widget.order['paymentPolicyAvailable'] == false) {
      return 'Cửa hàng đang chờ cập nhật dữ liệu thanh toán. Hãy tải lại đơn sau khi cập nhật.';
    }
    return null;
  }

  // Không giới hạn số lần trả vẫn cho phép nhận hàng trước, trả tiền sau.
  // Chỉ chủ cửa hàng nhập khoản chi; máy chủ kiểm tra điều kiện đã duyệt.
  String get _effectivePaid => AuthService.isOwner ? _paid.text : '0';

  Money get _receivedTotal {
    try {
      return _lines.fold(Money.zero, (sum, row) {
        final quantity = int.tryParse(row.qty.text) ?? 0;
        return quantity <= 0 ? sum : sum + Money.parse(row.price.text).times(quantity);
      });
    } on FormatException {
      return Money.zero;
    }
  }

  int _maximumFor(_ReceiveRow row) {
    final otherLots = _lines.where((other) => other != row && other.item['id'] == row.item['id'])
        .fold(0, (sum, other) => sum + (int.tryParse(other.qty.text) ?? 0));
    return ((row.item['remainingQty'] as num).toInt() - otherLots).clamp(0, 2147483647).toInt();
  }

  @override
  void initState() {
    super.initState();
    for (final item in _outstanding) {
      _lines.add(_ReceiveRow(item));
    }
  }

  @override
  void dispose() {
    for (final controller in [_code, _paid, _delivery, _note]) {
      controller.dispose();
    }
    for (final row in _lines) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhotos(bool camera) async {
    await act(() async {
      final added = await _photoSource.pick(camera: camera, limit: maxReceiptPhotos - _photos.length);
      if (_photos.length + added.length > maxReceiptPhotos) {
        throw const FormatException('Mỗi phiếu nhận được đính kèm tối đa 10 ảnh.');
      }
      if (mounted) setState(() => _photos.addAll(added));
    });
  }

  Future<void> _fillRemaining() async {
    await act(() async {
      final updates = <_ReceiveRow, int>{};
      final missing = <Json>[];
      for (final item in _outstanding) {
        final rows = _lines.where((row) => row.item['id'] == item['id']).toList();
        if (rows.isEmpty) { missing.add(item); continue; }
        final counted = rows.fold(0, (sum, row) => sum + quantityOf(row.qty.text, allowZero: true));
        final remaining = (item['remainingQty'] as num).toInt();
        if (counted > remaining) throw const FormatException('Có SKU đếm vượt phần còn thiếu. Điều chỉnh trước khi điền đủ.');
        // Giữ nguyên lượng đã chia vào từng lô, chỉ thêm phần thiếu vào lô đầu.
        updates[rows.first] = quantityOf(rows.first.qty.text, allowZero: true) + remaining - counted;
      }
      if (_lines.length + missing.length > 500) throw const FormatException('Phiếu nhận tối đa 500 dòng.');
      setState(() {
        for (final entry in updates.entries) {
          entry.key.qty.text = '${entry.value}';
        }
        for (final item in missing) {
          final row = _ReceiveRow(item)..qty.text = textOf(item['remainingQty']);
          _lines.add(row);
        }
      });
    });
  }

  Future<_ReceiveRow?> _chooseLot(List<_ReceiveRow> rows) => showModalBottomSheet<_ReceiveRow>(
    context: context, useSafeArea: true, isScrollControlled: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false, initialChildSize: 0.5, minChildSize: 0.3, maxChildSize: 0.9,
      builder: (_, controller) => ListView(controller: controller, padding: const EdgeInsets.all(16), children: [
        Text('Chọn lô cho ${object(rows.first.item['variant'])['sku']}',
          style: Theme.of(sheetContext).textTheme.titleMedium),
        for (final row in rows) ListTile(
          title: Text(row.lot.text.trim().isEmpty ? 'Lô chưa đặt số · Dòng ${rows.indexOf(row) + 1}' : 'Lô ${row.lot.text}'),
          subtitle: Text('HSD: ${row.expiry.text.isEmpty ? 'Chưa chọn' : row.expiry.text} · Đã đếm ${row.qty.text}'),
          trailing: const Icon(Icons.add_circle_outline),
          onTap: () => Navigator.pop(sheetContext, row),
        ),
      ]),
    ),
  );

  Future<void> _scanReceived() async {
    FocusScope.of(context).unfocus();
    setState(() => _scanning = true);
    try {
      await openCommerce<void>(context, CommerceScannerScreen(
        title: 'Quét kiểm nhận hàng',
        onScan: (code) async {
          if (!mounted || busy || _uncertain || _draft != null) {
            throw const FormatException('Phiếu không còn ở bước kiểm đếm.');
          }
          final matches = _outstanding.where((item) {
            final variant = object(item['variant']);
            return variant['barcode'] == code || variant['sku'] == code;
          }).toList();
          if (matches.length != 1) {
            throw const FormatException('Mã không khớp một SKU còn thiếu trong đơn mua này. Kiểm tra lại hàng giao.');
          }
          final item = matches.single;
          var rows = _lines.where((row) => row.item['id'] == item['id']).toList();
          final counted = rows.fold(0, (sum, row) => sum + quantityOf(row.qty.text, allowZero: true));
          final remaining = (item['remainingQty'] as num).toInt();
          if (counted >= remaining) throw const FormatException('SKU đã đếm đủ phần còn thiếu. Không thể quét thêm.');
          if (rows.isEmpty) {
            if (_lines.length >= 500) throw const FormatException('Phiếu nhận tối đa 500 dòng.');
            final row = _ReceiveRow(item);
            setState(() => _lines.add(row));
            rows = [row];
          }
          final row = rows.length == 1 ? rows.single : await _chooseLot(rows);
          if (!mounted || row == null) throw const FormatException('Chưa chọn lô. Quét lại mã này để tiếp tục.');
          setState(() {
            row.qty.text = '${quantityOf(row.qty.text, allowZero: true) + 1}';
            _lastScannedId = textOf(item['id']);
          });
          return 'Đã đếm ${object(item['variant'])['sku']}: ${counted + 1}/$remaining đơn vị';
        },
      ));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _addLot(_ReceiveRow row) async {
    await act(() async {
      if (_lines.length >= 500) throw const FormatException('Phiếu nhận tối đa 500 dòng.');
      setState(() => _lines.insert(_lines.indexOf(row) + 1, _ReceiveRow(row.item)));
    });
  }

  Future<void> _previewReceipt() async {
    FocusScope.of(context).unfocus();
    await act(() async {
      final body = buildReceiptPayload(widget.order, _code.text, _effectivePaid, _lines.map((line) => line.input).toList());
      if (_delivery.text.trim().isEmpty && _photos.isEmpty) {
        throw const FormatException('Đính kèm ảnh giao nhận hoặc nhập mã phiếu giao hàng / người giao.');
      }
      if (_receivedAt.isAfter(DateTime.now())) throw const FormatException('Thời điểm nhận không được ở tương lai.');
      body.addAll({
        'receivedAt': _receivedAt.toUtc().toIso8601String(),
        'deliveryReference': _delivery.text.trim().isEmpty ? null : _delivery.text.trim(),
        'deliveryNote': _note.text.trim(),
        'photoManifest': _photos.map((photo) => photo.manifest).toList(),
      });
      final draft = await widget.api.previewReceipt(textOf(widget.order['id']), body);
      if (mounted) setState(() => _draft = draft);
    });
  }

  Future<void> _confirmReceipt() async {
    await act(() async {
      final expiry = DateTime.tryParse(textOf(_draft!['expiresAt']));
      if (expiry == null || !DateTime.now().isBefore(expiry)) {
        setState(() => _draft = null);
        throw const FormatException('Bản nháp hết hạn. Hãy xem trước lại.');
      }
      // Không gửi lại tự động: máy chủ có thể đã nhập kho trước khi mất kết nối.
      try {
        await widget.api.confirmReceipt(textOf(widget.order['id']), textOf(_draft!['draftToken']), photos: List.unmodifiable(_photos));
      } catch (_) {
        if (mounted) setState(() => _uncertain = true);
        rethrow;
      }
      if (mounted) Navigator.pop(context, true);
    });
  }

  Future<void> _recoverReceipt() async {
    await act(() async {
      final page = await widget.api.receipts({'search': _code.text, 'poId': widget.order['id'], 'pageSize': 100});
      final matches = page.items.where((receipt) => receipt['receiptCode'] == _code.text);
      if (!mounted) return;
      if (matches.isEmpty) {
        setState(() {
          _uncertain = false;
          _draft = null;
          actionError = 'Chưa tìm thấy phiếu. Kiểm tra lại đơn và kho trước khi lập lại.';
        });
      } else {
        await openCommerce(context, PurchaseReceiptDetail(api: widget.api, id: textOf(matches.first['id'])));
        if (mounted) Navigator.pop(context, true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _blockedMessage;
    return PopScope(
      canPop: !busy && !_scanning,
      child: Scaffold(
        appBar: AppBar(title: Text('Nhận hàng · ${widget.order['poCode']}')),
        body: blocked != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(blocked)))
          : ListView(
              padding: const EdgeInsets.all(16),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                if (_uncertain) SoftSurfaceCard(color: AppTheme.pastelCream,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Chưa xác định kết quả nhận hàng. Tra mã ${_code.text} trước khi thử lại.'),
                    TextButton.icon(onPressed: busy ? null : _recoverReceipt,
                      icon: const Icon(Icons.manage_search), label: const Text('Tra cứu kết quả theo mã phiếu')),
                  ]),
                ),
                if (_draft == null) AbsorbPointer(absorbing: _locked,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SoftSurfaceCard(color: AppTheme.pastelSky, child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Kiểm nhận hàng', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: AppTheme.pastelSkyInk)),
                        const SizedBox(height: 6),
                        Text('Đã đếm $_counted/$_expected đơn vị · $_countedSku/${_outstanding.length} SKU'),
                      ],
                    )),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (supportsCommerceCamera) FilledButton.icon(onPressed: _scanReceived,
                        icon: const Icon(Icons.qr_code_scanner), label: const Text('Quét kiểm nhận')),
                      OutlinedButton.icon(onPressed: _fillRemaining,
                        icon: const Icon(Icons.done_all), label: const Text('Điền đủ phần còn thiếu')),
                    ]),
                    const SizedBox(height: 12),
                    for (final row in _lines) Padding(key: ObjectKey(row), padding: const EdgeInsets.only(bottom: 12),
                      child: CommerceCard(title: variantLabel(row.item), children: [
                        Text('Còn thiếu ${row.item['remainingQty']} trong đơn mua'),
                        if (_lastScannedId == textOf(row.item['id'])) const Align(alignment: Alignment.centerLeft,
                          child: Chip(avatar: Icon(Icons.check_circle_outline, size: 18), label: Text('Vừa quét'))),
                        MobileQuantityField(controller: row.qty, label: 'Thực nhận', minimum: 0,
                          maximum: _maximumFor(row), enabled: !_locked, onChanged: () => setState(() {})),
                        CommerceField(row.price, 'Giá nhận thực tế', money: true,
                          readOnly: !AuthService.isOwner, onChanged: (_) => setState(() {})),
                        if (object(object(row.item['variant'])['template'])['hasLotTracking'] == true) ...[
                          CommerceField(row.lot, 'Số lô', maxLength: 100),
                          DateField(row.expiry, 'Hạn sử dụng'),
                          DateField(row.manufacturing, 'Ngày sản xuất (tùy chọn)'),
                          TextButton.icon(onPressed: () => _addLot(row), icon: const Icon(Icons.call_split),
                            label: const Text('Thêm lô cho SKU này')),
                        ],
                        Align(alignment: Alignment.centerRight, child: TextButton.icon(
                          onPressed: () => setState(() { _lines.remove(row); row.dispose(); }),
                          icon: const Icon(Icons.delete_outline, size: 18), label: const Text('Bỏ dòng'),
                        )),
                      ]),
                    ),
                    ActualTimeField(label: 'Thời điểm thực nhận', value: _receivedAt,
                      onChanged: (value) => setState(() => _receivedAt = value)),
                    CommerceField(_delivery, 'Mã phiếu giao hàng / Người giao', maxLength: 255),
                    CollapsibleNoteField(controller: _note, label: 'Ghi chú giao nhận', readOnly: _locked),
                    ReceiptSelectedPhotos(photos: _photos,
                      onCamera: () => _pickPhotos(true), onGallery: () => _pickPhotos(false),
                      onRemove: (index) => setState(() => _photos.removeAt(index))),
                    if (AuthService.isOwner) CommerceField(_paid, 'Trả NCC ngay',
                      money: true, onChanged: (_) => setState(() {})),
                    if ((num.tryParse(_effectivePaid) ?? 0) > 0) ShiftPanel(service: widget.api, domain: 'purchases'),
                  ]),
                ),
                if (_draft != null) CommerceCard(title: 'Kiểm tra phiếu nhận trước khi nhập kho', children: [
                  InfoRow('Mã phiếu', _code.text),
                  InfoRow('Tiền hàng', moneyLabel(_draft!['totalAmount'])),
                  if (canPurchaseFinance) InfoRow('Trả ngay', moneyLabel(object(_draft!['receipt'])['paidAmount'])),
                  if (canPurchaseFinance) InfoRow('Còn nợ', moneyLabel(_draft!['debtAmount'])),
                  if (_delivery.text.trim().isNotEmpty) InfoRow('Mã phiếu / Người giao', _delivery.text.trim()),
                  if (_photos.isNotEmpty) ReceiptSelectedPhotos(photos: _photos),
                  for (final item in records(object(_draft!['receipt'])['items']))
                    InfoRow('Nhận ${item['receivedQty']} · ${item['lotNumber'] ?? ''}', moneyLabel(item['actualCost'])),
                  TextButton(onPressed: _locked ? null : () => setState(() => _draft = null),
                    child: const Text('Quay lại kiểm đếm')),
                ]),
              ],
            ),
        bottomNavigationBar: blocked != null ? null : MobileCommerceBar(
          title: _draft == null ? 'Tiền hàng thực nhận' : 'Tiền hàng xác nhận',
          value: moneyLabel(_draft == null ? _receivedTotal.toString() : _draft!['totalAmount']),
          subtitle: _draft == null ? 'Đã đếm $_counted/$_expected đơn vị · $_countedSku/${_outstanding.length} SKU'
              : '',
          label: _draft == null ? 'Xem trước phiếu nhận'
              : AuthService.isOwner ? 'Xác nhận nhập kho' : 'Xác nhận số hàng thực nhận',
          onPressed: _locked || (_draft == null && _counted <= 0) ? null
              : _draft == null ? _previewReceipt : _confirmReceipt,
          busy: busy, error: actionError,
        ),
      ),
    );
  }
}
