import 'package:material_ui/material_ui.dart';

import '../../../core/auth/permission_gate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/mobile_commerce_controls.dart';
import '../../auth/services/auth_service.dart';
import '../../commerce/models/commerce_models.dart';
import '../../commerce/support/commerce_actions.dart';
import '../../commerce/support/commerce_formatters.dart';
import '../../commerce/support/commerce_navigation.dart';
import '../../commerce/support/commerce_permissions.dart';
import '../../commerce/widgets/commerce_display.dart';
import '../../commerce/widgets/commerce_scanner_screen.dart';
import '../../commerce/widgets/shift_panel.dart';
import '../../commerce/widgets/variant_picker.dart';
import '../services/sale_draft_store.dart';
import '../services/sales_service.dart';
import 'customers_screen.dart';
import 'sale_detail_screen.dart';

class SaleEditorScreen extends StatefulWidget {
  const SaleEditorScreen({super.key, required this.api});
  final SalesService api;
  @override
  State<SaleEditorScreen> createState() => _SaleEditorScreenState();
}

class _CartLine {
  _CartLine(this.variant, {String count = '1'})
    : quantity = TextEditingController(text: count);
  final Json variant;
  final TextEditingController quantity;
}

class _SaleEditorScreenState extends State<SaleEditorScreen>
    with CommerceActions {
  String _code = documentCode('POS');
  final List<_CartLine> _lines = [];
  Json? _customer;
  SaleDraftStore? _store;
  bool _uncertain = false, _loading = true, _scanning = false, _draftBlocked = false;
  String? _draftError, _draftNotice;

  bool get _locked => busy || _uncertain || _loading || _scanning || _draftBlocked;

  @override
  void initState() {
    super.initState();
    _restoreDraft();
  }

  Future<void> _restoreDraft() async {
    try {
      final store = await SaleDraftStore.open();
      if (!mounted) return;
      _store = store;
      final draft = store.load();
      if (draft != null) {
        final lines = records(draft['lines']);
        final code = textOf(draft['code']);
        if (lines.length > 500 || !RegExp(r'^POS-\d+$').hasMatch(code)) {
          throw const FormatException('Giỏ nháp không hợp lệ. Xóa nháp để bắt đầu lại.');
        }
        final ids = <String>{};
        for (final line in lines) {
          final variant = object(line['variant']);
          final id = textOf(variant['id']);
          if (id.isEmpty || !ids.add(id)) {
            throw const FormatException('Giỏ nháp có sản phẩm không hợp lệ.');
          }
          Money.parse(variant['basePrice']);
        }
        _code = code;
        _uncertain = draft['uncertain'] == true;
        final customer = object(draft['customer']);
        _customer = textOf(customer['id']).isEmpty ? null : customer;
        for (final line in lines) {
          _lines.add(_CartLine(object(line['variant']), count: textOf(line['quantity'])));
        }
        _draftNotice = 'Đã khôi phục giỏ nháp.';
      }
    } catch (_) {
      if (mounted) {
        _draftBlocked = true;
        _draftError = 'Không đọc được giỏ nháp. Giỏ cũ chưa bị ghi đè. Dùng nút xóa nháp để bắt đầu lại.';
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Json get _snapshot => {
    'version': 1,
    'code': _code,
    'uncertain': _uncertain,
    if (_customer != null) 'customer': {
      'id': _customer!['id'],
      'name': _customer!['name'],
    },
    'lines': _lines.map((line) => {
      'variant': {
        for (final key in ['id', 'sku', 'barcode', 'productName', 'basePrice', 'onHand'])
          key: line.variant[key],
      },
      'quantity': line.quantity.text,
    }).toList(),
  };

  Future<void> _persistDraft() async {
    final store = _store;
    if (store == null || _draftBlocked) return;
    try {
      await store.save(_snapshot);
      if (mounted && _draftError != null) setState(() => _draftError = null);
    } catch (_) {
      if (mounted) {
        setState(() => _draftError = 'Chưa lưu được nháp. Giữ màn hình này và thử lại trước khi thoát.');
      }
    }
  }

  void changed() {
    setState(() {});
    _persistDraft();
  }

  Future<void> _discardDraft() async {
    if (!await confirmCommerce(context, 'Xóa giỏ nháp?', 'Bỏ các sản phẩm đang chọn trên điện thoại?')) return;
    if (!mounted) return;
    await act(() async {
      final store = _store ?? await SaleDraftStore.open();
      await store.save(null);
      if (!mounted) return;
      for (final line in _lines) {
        line.quantity.dispose();
      }
      setState(() {
        _store = store;
        _lines.clear();
        _customer = null;
        _code = documentCode('POS');
        _draftError = null;
        _draftNotice = null;
        _draftBlocked = false;
      });
    });
  }

  @override
  void dispose() {
    for (final line in _lines) {
      line.quantity.dispose();
    }
    super.dispose();
  }

  List<Json> items() {
    if (_lines.isEmpty || _lines.length > 500) {
      throw const FormatException('Giỏ hàng cần từ 1 đến 500 SKU.');
    }
    return _lines.map((line) => <String, dynamic>{
      'variantId': line.variant['id'],
      'quantity': quantityOf(line.quantity.text),
    }).toList();
  }

  Money get estimatedTotal {
    var total = Money.zero;
    for (final line in _lines) {
      try {
        total = total + Money.parse(line.variant['basePrice']).times(quantityOf(line.quantity.text));
      } on FormatException {
        // Giữ giỏ hàng chỉnh sửa được khi người dùng đang nhập số lượng.
      }
    }
    return total;
  }

  int get _quantity => _lines.fold(0, (sum, line) => sum + (int.tryParse(line.quantity.text) ?? 0));

  void add(Json variant) {
    final existing = _lines.where((line) => line.variant['id'] == variant['id']);
    if (existing.isNotEmpty) {
      final line = existing.first;
      final count = quantityOf(line.quantity.text);
      if (count == 2147483647) throw const FormatException('Số lượng đã đạt giới hạn.');
      line.quantity.text = '${count + 1}';
    } else {
      if (_lines.length >= 500) throw const FormatException('Giỏ hàng tối đa 500 SKU.');
      _lines.add(_CartLine(variant));
    }
    changed();
  }

  Future<void> _chooseProduct() async {
    final variant = await openCommerce<Json>(context, VariantPicker(service: widget.api));
    if (variant != null && mounted) await act(() async => add(variant));
  }

  Future<void> _scanProducts() async {
    FocusScope.of(context).unfocus();
    setState(() => _scanning = true);
    try {
      await openCommerce<void>(context, CommerceScannerScreen(
        title: 'Quét sản phẩm bán',
        onScan: (code) async {
          final cached = _lines.map((line) => line.variant).where(
            (variant) => variant['barcode'] == code || variant['sku'] == code,
          ).toList();
          final matches = cached.length == 1 ? cached : records((await widget.api.variants(code))['items']).where(
            (variant) => variant['barcode'] == code || variant['sku'] == code,
          ).toList();
          if (matches.length != 1) {
            throw const FormatException('Không tìm thấy một SKU khớp mã. Dùng chọn sản phẩm để tìm.');
          }
          if (!mounted) throw const FormatException('Giỏ hàng đã đóng.');
          add(matches.single);
          return 'Đã thêm ${matches.single['sku']} · Giỏ hiện có $_quantity đơn vị';
        },
      ));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _openOrder(Json order, {String? notice}) async {
    try {
      await _store?.save(null);
    } catch (_) {
      // Nháp còn mã đơn để tra cứu nếu bộ nhớ máy chưa xóa được.
      notice = '${notice == null ? '' : '$notice\n'}Chưa xóa được giỏ nháp trên máy. Tra cứu theo mã đơn nếu mở lại giỏ.';
    }
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(
      builder: (_) => SaleDetailScreen(api: widget.api, id: textOf(order['id']), notice: notice),
    ));
  }

  Future<void> _checkout() async {
    FocusScope.of(context).unfocus();
    await act(() async {
      final lines = items();
      final shift = await widget.api.shift('sales');
      if (shift == null) throw const FormatException('Cần mở ca của bạn trước khi tạo đơn.');
      final preview = await widget.api.preview(lines);
      if (!mounted) return;
      // Lưu trạng thái chưa rõ kết quả trước POST để mở lại app vẫn phải tra cứu.
      final store = _store ?? await SaleDraftStore.open();
      _store = store;
      setState(() => _uncertain = true);
      try {
        await store.save(_snapshot);
      } catch (_) {
        if (mounted) setState(() => _uncertain = false);
        rethrow;
      }
      if (!mounted) return;
      final order = await widget.api.create({
        'orderCode': _code,
        'shiftId': shift['id'],
        if (_customer != null) 'customerId': _customer!['id'],
        'items': lines,
      });
      if (!mounted) return;
      final changedAmount = Money.parse(order['totalNetAmount']).compareTo(Money.parse(preview['totalNetAmount'])) != 0;
      await _openOrder(order, notice: changedAmount
          ? 'Giá hoặc khuyến mãi đã thay đổi. Kiểm tra tổng mới trước khi thu tiền.'
          : null);
    });
  }

  Future<void> _recoverOrder() async {
    await act(() async {
      final page = await widget.api.orders({'search': _code, 'pageSize': 100});
      final matches = page.items.where((order) => order['orderCode'] == _code);
      if (!mounted) return;
      if (matches.isNotEmpty) {
        await _openOrder(matches.first);
      } else {
        setState(() {
          _uncertain = false;
          _draftNotice = 'Chưa tìm thấy đơn theo mã $_code. Lần tạo tiếp theo vẫn dùng mã này.';
        });
        await _persistDraft();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!canSaleWrite || !AuthService.hasPermission('inventory.read')) {
      return const Scaffold(body: PermissionDeniedView(message: 'Tạo đơn tại quầy cần quyền tạo đơn và xem kho.'));
    }
    return PopScope(
      canPop: !busy && !_loading && !_scanning,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bán hàng tại quầy'),
          actions: [IconButton(
            tooltip: 'Xóa giỏ nháp',
            onPressed: busy || _uncertain || _loading || _scanning ? null : _discardDraft,
            icon: const Icon(Icons.delete_outline),
          )],
        ),
        body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            SoftSurfaceCard(
              color: AppTheme.pastelMint,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Giỏ hàng', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: AppTheme.pastelMintInk)),
                const SizedBox(height: 6),
                Text('${_lines.length} SKU · $_quantity đơn vị trong giỏ'),
              ]),
            ),
            if (_draftNotice != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(_draftNotice!)),
            AbsorbPointer(
              absorbing: _locked,
              child: ShiftPanel(service: widget.api, domain: 'sales'),
            ),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (supportsCommerceCamera) FilledButton.icon(
                onPressed: _locked ? null : _scanProducts,
                icon: const Icon(Icons.qr_code_scanner), label: const Text('Quét liên tục'),
              ),
              OutlinedButton.icon(onPressed: _locked ? null : _chooseProduct,
                icon: const Icon(Icons.add_shopping_cart), label: const Text('Chọn sản phẩm')),
            ]),
            const SizedBox(height: 16),
            if (_lines.isEmpty) const SoftSurfaceCard(
              child: Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Column(children: [
                Icon(Icons.shopping_bag_outlined, size: 40, color: AppTheme.muted),
                SizedBox(height: 12),
                Text('Giỏ hàng trống', textAlign: TextAlign.center),
              ])),
            ),
            for (final line in _lines) Padding(
              key: ObjectKey(line), padding: const EdgeInsets.only(bottom: 12),
              child: CommerceCard(title: '${line.variant['sku']} · ${line.variant['productName']}', children: [
                InfoRow('Giá niêm yết', moneyLabel(line.variant['basePrice'])),
                Text('Tồn tham khảo: ${line.variant['onHand']}'),
                MobileQuantityField(controller: line.quantity, enabled: !_locked, onChanged: changed),
                Align(alignment: Alignment.centerRight, child: TextButton.icon(
                  onPressed: _locked ? null : () {
                    _lines.remove(line);
                    line.quantity.dispose();
                    changed();
                  },
                  icon: const Icon(Icons.delete_outline, size: 18), label: const Text('Bỏ sản phẩm'),
                )),
              ]),
            ),
            ExpansionTile(
              title: Text(_customer == null ? 'Khách vãng lai' : textOf(_customer!['name'])),
              children: [
                ListTile(
                  title: Text(_customer == null ? 'Khách vãng lai' : textOf(_customer!['name'])),
                  trailing: const Icon(Icons.person_search),
                  onTap: _locked ? null : () async {
                    final customer = await openCommerce<Json>(context, CustomersScreen(api: widget.api, picking: true));
                    if (customer != null && mounted) { _customer = customer; changed(); }
                  },
                ),
                if (_customer != null) TextButton(
                  onPressed: _locked ? null : () { _customer = null; changed(); },
                  child: const Text('Bán khách vãng lai'),
                ),
              ],
            ),
            if (_uncertain) SoftSurfaceCard(color: AppTheme.pastelCream,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Chưa xác định kết quả tạo đơn $_code. Tra cứu trước khi tiếp tục.'),
                TextButton.icon(onPressed: busy ? null : _recoverOrder,
                  icon: const Icon(Icons.manage_search), label: const Text('Tra cứu kết quả tạo đơn')),
              ]),
            ),
            ErrorNotice(_draftError),
          ],
        ),
        bottomNavigationBar: _loading ? null : MobileCommerceBar(
          title: 'Tạm tính · $_quantity đơn vị', value: moneyLabel(estimatedTotal.toString()),
          label: 'Tiếp tục thanh toán',
          error: actionError, busy: busy,
          onPressed: _locked || _lines.isEmpty ? null : _checkout,
        ),
      ),
    );
  }
}
