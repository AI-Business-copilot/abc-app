import 'package:material_ui/material_ui.dart';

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

enum _ReceiveMode { loose, ordered, custom }

class _ReceiveRow {
  _ReceiveRow(this.item) {
    mode = hasOrderedPack ? _ReceiveMode.ordered : _ReceiveMode.loose;
    price.text = textOf(hasOrderedPack ? item['purchasePrice'] : item['unitPrice']);
    unit.text = textOf(item['purchaseUnit']);
    factor.text = hasOrderedPack ? textOf(item['unitsPerPurchase']) : '1';
    group.text = textOf(item['purchaseGroup']);
    extraPrice.text = textOf(item['extraPrice'] ?? item['unitPrice']);
    showExtra = hasOrderedPack && ((item['extraQty'] as num?) ?? 0) > 0;
  }
  final Json item;
  final qty = TextEditingController(text: '0'),
      price = TextEditingController(),
      unit = TextEditingController(),
      factor = TextEditingController(text: '1'),
      group = TextEditingController(),
      extraQty = TextEditingController(text: '0'),
      extraPrice = TextEditingController(),
      lot = TextEditingController(),
      expiry = TextEditingController(),
      manufacturing = TextEditingController();
  late _ReceiveMode mode;
  bool showExtra = false;
  final _saved = <_ReceiveMode, List<String>>{};

  bool get hasOrderedPack => textOf(item['purchaseUnit']).trim().isNotEmpty &&
      ((item['unitsPerPurchase'] as num?) ?? 0) > 0 && item['purchasePrice'] != null;
  bool get packed => mode != _ReceiveMode.loose;
  String get baseUnit => purchaseBaseUnit(item);
  String get receiveUnit => packed ? (unit.text.trim().isEmpty ? 'thùng/lô' : unit.text.trim()) : baseUnit;
  int get units => packed ? (int.tryParse(factor.text) ?? 0) : 1;
  int get quantity => int.tryParse(qty.text) ?? 0;
  int get extra => packed && showExtra ? (int.tryParse(extraQty.text) ?? 0) : 0;
  int get baseQty => quantity * units + extra;

  void changeMode(_ReceiveMode next) {
    if (next == mode) return;
    final previousQty = baseQty;
    final previousFactor = units;
    final previousPrice = price.text;
    _saved[mode] = [qty.text, price.text, unit.text, factor.text,
      extraQty.text, extraPrice.text, showExtra ? '1' : '0'];
    final previousPacked = packed;
    mode = next;
    final saved = _saved[next];
    if (saved != null) {
      qty.text = saved[0]; price.text = saved[1]; unit.text = saved[2];
      factor.text = saved[3]; extraQty.text = saved[4]; extraPrice.text = saved[5];
      showExtra = saved[6] == '1';
      return;
    }
    if (next == _ReceiveMode.loose) {
      qty.text = '$previousQty';
      price.text = textOf(item['unitPrice']);
      showExtra = false;
    } else {
      if (next == _ReceiveMode.ordered) {
        unit.text = textOf(item['purchaseUnit']);
        factor.text = textOf(item['unitsPerPurchase']);
        price.text = textOf(item['purchasePrice']);
      } else if (!previousPacked) {
        unit.text = '';
        factor.text = '1';
        price.text = previousPrice;
      }
      final divisor = units > 0 ? units : 1;
      qty.text = '${previousQty ~/ divisor}';
      extraQty.text = '${previousQty % divisor}';
      showExtra = extra > 0 || previousQty % divisor > 0;
      extraPrice.text = textOf(item['extraPrice'] ?? item['unitPrice']);
    }
    // Không dùng giá cả kiện làm giá một sản phẩm khi chuyển hình thức nhận.
    if (next == _ReceiveMode.custom && previousPacked && previousFactor <= 0) price.clear();
  }

  String _sourcePrice = '', _sourceFactor = '', _lastScaledPrice = '';
  void rememberPrice() {
    _sourcePrice = price.text;
    _sourceFactor = factor.text;
    _lastScaledPrice = price.text;
  }

  void changeFactor() {
    if (price.text != _lastScaledPrice) return;
    try {
      price.text = rescalePurchasePrice(_sourcePrice,
        quantityOf(_sourceFactor), quantityOf(factor.text));
      _lastScaledPrice = price.text;
    } on FormatException {
      // Giữ giá đang nhập; bước xem trước sẽ báo quy cách chưa hợp lệ.
    }
  }

  void addBaseUnits(int count, {bool scanned = false}) {
    if (!packed) {
      qty.text = '${quantityOf(qty.text, allowZero: true) + count}';
      return;
    }
    final divisor = quantityOf(factor.text);
    final packs = scanned ? 0 : count ~/ divisor;
    final loose = scanned ? count : count % divisor;
    qty.text = '${quantityOf(qty.text, allowZero: true) + packs}';
    extraQty.text = '${extra + loose}';
    if (loose > 0) showExtra = true;
  }

  void dispose() {
    for (final controller in [qty, price, unit, factor, group, extraQty, extraPrice, lot, expiry, manufacturing]) {
      controller.dispose();
    }
  }

  ReceiveLine get input => ReceiveLine(
    poItemId: textOf(item['id']), qty: qty.text, price: price.text,
    lot: lot.text, expiration: expiry.text, manufacturing: manufacturing.text,
    purchaseUnit: packed ? unit.text : null,
    unitsPerPurchase: packed ? factor.text : null,
    purchaseGroup: group.text,
    extraQty: packed && showExtra ? extraQty.text : null,
    extraPrice: packed && showExtra ? extraPrice.text : null,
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
  int get _counted => _lines.fold(0, (sum, row) => sum + row.baseQty);
  int get _countedSku => _lines.where((row) => row.baseQty > 0)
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
      return _lines.fold(Money.zero, (sum, row) => sum + row.input.amount);
    } on FormatException {
      return Money.zero;
    }
  }

  int _availableFor(_ReceiveRow row) {
    final otherLots = _lines.where((other) => other != row && other.item['id'] == row.item['id'])
        .fold(0, (sum, other) => sum + other.baseQty);
    return ((row.item['remainingQty'] as num).toInt() - otherLots).clamp(0, 2147483647).toInt();
  }

  int _maximumFor(_ReceiveRow row) => row.units <= 0 ? 0
      : ((_availableFor(row) - row.extra) ~/ row.units).clamp(0, 2147483647).toInt();

  int _maximumExtraFor(_ReceiveRow row) =>
      (_availableFor(row) - row.quantity * row.units).clamp(0, 2147483647).toInt();

  String get _progress {
    final units = _outstanding.map(purchaseBaseUnit).toSet();
    final unit = units.length == 1 ? units.single : 'đơn vị cơ sở';
    return 'Đã đếm $_counted/$_expected $unit · $_countedSku/${_outstanding.length} SKU';
  }

  String _rowTotal(_ReceiveRow row) {
    try { return moneyLabel(row.input.amount.toString()); }
    on FormatException { return '—'; }
  }

  @override
  void initState() {
    super.initState();
    for (final item in _outstanding) {
      _lines.add(_ReceiveRow(item)..rememberPrice());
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
        final counted = rows.fold(0, (sum, row) => sum + row.input.baseQty);
        final remaining = (item['remainingQty'] as num).toInt();
        if (counted > remaining) throw const FormatException('Có SKU đếm vượt phần còn thiếu. Điều chỉnh trước khi điền đủ.');
        // Giữ nguyên lượng đã chia vào từng lô, chỉ thêm phần thiếu vào lô đầu.
        updates[rows.first] = remaining - counted;
      }
      if (_lines.length + missing.length > 500) throw const FormatException('Phiếu nhận tối đa 500 dòng.');
      setState(() {
        for (final entry in updates.entries) {
          entry.key.addBaseUnits(entry.value);
        }
        for (final item in missing) {
          final row = _ReceiveRow(item)..rememberPrice();
          row.addBaseUnits((item['remainingQty'] as num).toInt());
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
        Text('Chọn dòng nhận cho ${object(rows.first.item['variant'])['sku']}',
          style: Theme.of(sheetContext).textTheme.titleMedium),
        for (final row in rows) ListTile(
          title: Text('Dòng ${rows.indexOf(row) + 1} · ${row.packed ? row.receiveUnit : 'Nhận lẻ'}'
            '${row.lot.text.trim().isEmpty ? '' : ' · Lô SX ${row.lot.text.trim()}'}'),
          subtitle: Text('Đã đếm ${row.baseQty} ${row.baseUnit}'
            '${row.expiry.text.isEmpty ? '' : ' · HSD: ${row.expiry.text}'}'),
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
          final counted = rows.fold(0, (sum, row) => sum + row.input.baseQty);
          final remaining = (item['remainingQty'] as num).toInt();
          if (counted >= remaining) throw const FormatException('SKU đã đếm đủ phần còn thiếu. Không thể quét thêm.');
          if (rows.isEmpty) {
            if (_lines.length >= 500) throw const FormatException('Phiếu nhận tối đa 500 dòng.');
            final row = _ReceiveRow(item)..rememberPrice();
            setState(() => _lines.add(row));
            rows = [row];
          }
          final row = rows.length == 1 ? rows.single : await _chooseLot(rows);
          if (!mounted || row == null) throw const FormatException('Chưa chọn dòng nhận. Quét lại mã này để tiếp tục.');
          setState(() {
            row.addBaseUnits(1, scanned: true);
            _lastScannedId = textOf(item['id']);
          });
          return 'Đã đếm ${object(item['variant'])['sku']}: ${counted + 1}/$remaining ${purchaseBaseUnit(item)}';
        },
      ));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _addLine(Json item, {_ReceiveRow? after}) async {
    await act(() async {
      if (_lines.length >= 500) throw const FormatException('Phiếu nhận tối đa 500 dòng.');
      setState(() => _lines.insert(after == null ? _lines.length : _lines.indexOf(after) + 1,
        _ReceiveRow(item)..rememberPrice()));
    });
  }

  Widget _previewLine(Json item) {
    final matches = records(widget.order['purchaseOrderItems'])
        .where((source) => source['id'] == item['poItemId']);
    final source = matches.isEmpty ? <String, dynamic>{} : matches.first;
    final line = <String, dynamic>{'variant': source['variant'], ...item};
    final unit = item['purchaseQty'] == null ? purchaseBaseUnit(source) : textOf(item['purchaseUnit']);
    final price = item['purchasePrice'] ?? item['actualCost'];
    final qty = (item['purchaseQty'] ?? item['receivedQty']) as num;
    final total = Money.parse(price).times(qty.toInt());
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(variantLabel(source)),
      subtitle: Text('${purchaseQuantityLabel(line)}\nGiá nhận: ${moneyLabel(price)} / $unit'
        '${textOf(item['lotNumber']).isEmpty ? '' : '\nLô sản xuất: ${item['lotNumber']} · HSD: ${dayOf(item['expirationDate'])}'}'),
      trailing: Text(moneyLabel(total.toString())),
    );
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
                        Text(_progress),
                      ],
                    )),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (supportsCommerceCamera) FilledButton.icon(onPressed: _scanReceived,
                        icon: const Icon(Icons.qr_code_scanner), label: const Text('Quét kiểm nhận')),
                      OutlinedButton.icon(onPressed: _fillRemaining,
                        icon: const Icon(Icons.done_all), label: const Text('Điền đủ phần còn thiếu')),
                    ]),
                    if (supportsCommerceCamera) const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text('Quét mã SKU: mỗi lần cộng 1 sản phẩm lẻ.'),
                    ),
                    const SizedBox(height: 12),
                    for (final row in _lines) Padding(key: ObjectKey(row), padding: const EdgeInsets.only(bottom: 12),
                      child: CommerceCard(title: variantLabel(row.item), children: [
                        Text('Còn thiếu ${row.item['remainingQty']} ${row.baseUnit} trong đơn mua'),
                        if (row.hasOrderedPack) Text('Đã đặt: ${purchaseQuantityLabel(row.item, qtyKey: 'orderedQty')}'),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<_ReceiveMode>(
                          initialValue: row.mode,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Hình thức nhận / Quy cách'),
                          items: [
                            DropdownMenuItem(value: _ReceiveMode.loose, child: Text('Nhận lẻ (${row.baseUnit})')),
                            if (row.hasOrderedPack) DropdownMenuItem(value: _ReceiveMode.ordered,
                              child: Text('${row.item['purchaseUnit']} (${row.item['unitsPerPurchase']} ${row.baseUnit})')),
                            const DropdownMenuItem(value: _ReceiveMode.custom, child: Text('Thùng / hộp / lô khác…')),
                          ],
                          onChanged: _locked ? null : (value) {
                            if (value != null) setState(() { row.changeMode(value); row.rememberPrice(); });
                          },
                        ),
                        if (row.mode == _ReceiveMode.custom) ...[
                          CommerceField(row.unit, 'Tên đơn vị nhận (Thùng, Hộp, Lô…)', maxLength: 50,
                            onChanged: (_) => setState(() {})),
                          CommerceField(row.factor, 'Số ${row.baseUnit} trong 1 đơn vị nhận', integer: true,
                            onChanged: (_) => setState(row.changeFactor)),
                        ],
                        if (row.packed) Padding(padding: const EdgeInsets.only(top: 8),
                          child: Text('1 ${row.receiveUnit} = ${row.factor.text} ${row.baseUnit}',
                            style: const TextStyle(fontWeight: FontWeight.w700))),
                        if (_lastScannedId == textOf(row.item['id'])) const Align(alignment: Alignment.centerLeft,
                          child: Chip(avatar: Icon(Icons.check_circle_outline, size: 18), label: Text('Vừa quét'))),
                        MobileQuantityField(controller: row.qty, label: 'Thực nhận (${row.receiveUnit})', minimum: 0,
                          maximum: _maximumFor(row), enabled: !_locked, onChanged: () => setState(() {})),
                        CommerceField(row.price, 'Giá nhận / ${row.receiveUnit} (đ)', money: true,
                          readOnly: !AuthService.isOwner, onChanged: (_) => setState(row.rememberPrice)),
                        if (row.packed && !row.showExtra) Align(alignment: Alignment.centerLeft,
                          child: TextButton.icon(onPressed: () => setState(() => row.showExtra = true),
                            icon: const Icon(Icons.add), label: const Text('Thêm hàng lẻ đi kèm'))),
                        if (row.packed && row.showExtra) ...[
                          const Text('Hàng lẻ đi kèm', style: TextStyle(fontWeight: FontWeight.w700)),
                          MobileQuantityField(controller: row.extraQty, label: 'Thực nhận lẻ (${row.baseUnit})', minimum: 0,
                            maximum: _maximumExtraFor(row), enabled: !_locked, onChanged: () => setState(() {})),
                          CommerceField(row.extraPrice, 'Giá nhận / ${row.baseUnit} lẻ (đ)', money: true,
                            readOnly: !AuthService.isOwner, onChanged: (_) => setState(() {})),
                          Align(alignment: Alignment.centerLeft,
                            child: TextButton(onPressed: () => setState(() {
                              row.extraQty.text = '0'; row.showExtra = false;
                            }), child: const Text('Bỏ hàng lẻ đi kèm'))),
                        ],
                        if (object(object(row.item['variant'])['template'])['hasLotTracking'] == true) ...[
                          CommerceField(row.lot, 'Mã lô sản xuất', maxLength: 100),
                          DateField(row.expiry, 'Hạn sử dụng', required: true),
                          DateField(row.manufacturing, 'Ngày sản xuất (tùy chọn)'),
                          TextButton.icon(onPressed: () => _addLine(row.item, after: row), icon: const Icon(Icons.call_split),
                            label: const Text('Thêm lô sản xuất cho SKU này')),
                        ],
                        if (row.group.text.isNotEmpty) Text('Nhóm kiện: ${row.group.text}'),
                        const SizedBox(height: 8),
                        Text('Thực nhận: ${row.baseQty} ${row.baseUnit} · ${_rowTotal(row)}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (row.baseQty > _availableFor(row)) Text('Tổng nhận vượt số còn thiếu của SKU.',
                          style: TextStyle(color: Theme.of(context).colorScheme.error)),
                        Align(alignment: Alignment.centerRight, child: TextButton.icon(
                          onPressed: () => setState(() { _lines.remove(row); row.dispose(); }),
                          icon: const Icon(Icons.delete_outline, size: 18), label: const Text('Bỏ dòng'),
                        )),
                      ]),
                    ),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final item in _outstanding) OutlinedButton(
                        onPressed: () => _addLine(item),
                        child: Text('+ Dòng ${object(item['variant'])['sku']}'),
                      ),
                    ]),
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
                  for (final item in records(object(_draft!['receipt'])['items'])) _previewLine(item),
                  TextButton(onPressed: _locked ? null : () => setState(() => _draft = null),
                    child: const Text('Quay lại kiểm đếm')),
                ]),
              ],
            ),
        bottomNavigationBar: blocked != null ? null : MobileCommerceBar(
          title: _draft == null ? 'Tiền hàng thực nhận' : 'Tiền hàng xác nhận',
          value: moneyLabel(_draft == null ? _receivedTotal.toString() : _draft!['totalAmount']),
          subtitle: _draft == null ? _progress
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
