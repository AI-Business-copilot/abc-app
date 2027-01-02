import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_actions.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/commerce_fields.dart';
import 'package:abc_app/features/commerce/widgets/commerce_list.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:material_ui/material_ui.dart';

class PurchaseOrderEditor extends StatefulWidget {
  const PurchaseOrderEditor({
    super.key,
    required this.api,
    this.order,
    this.supplier,
    this.initialProducts = const [],
  });
  final PurchasesService api;
  final Json? order, supplier;
  final List<Json> initialProducts;
  @override
  State<PurchaseOrderEditor> createState() => _PurchaseOrderEditorState();
}

class _OrderLine {
  _OrderLine(this.product, String qty, String price)
    : quantity = TextEditingController(text: qty),
      price = TextEditingController(text: price);
  final Json product;
  final TextEditingController quantity, price;
  void dispose() {
    quantity.dispose();
    price.dispose();
  }
}

class _PurchaseOrderEditorState extends State<PurchaseOrderEditor>
    with CommerceActions {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _code, _orderDate, _delivery;
  Json? _supplier;
  final List<_OrderLine> _lines = [];
  @override
  void initState() {
    super.initState();
    final order = widget.order;
    _code = TextEditingController(
      text: textOf(order?['poCode'] ?? documentCode('PO')),
    );
    _orderDate = TextEditingController(
      text: order == null ? shopToday() : dayOf(order['orderDate']),
    );
    _delivery = TextEditingController(
      text: dayOf(order?['expectedDeliveryDate']),
    );
    _supplier =
        widget.supplier ??
        (order == null
            ? null
            : {...object(order['supplier']), 'id': order['supplierId']});
    for (final item in records(order?['purchaseOrderItems'])) {
      _lines.add(
        _OrderLine(
          {
            'id': item['variantId'],
            'sku': object(item['variant'])['sku'],
            'productName': object(object(item['variant'])['template'])['name'],
          },
          textOf(item['orderedQty']),
          textOf(item['unitPrice']),
        ),
      );
    }
    for (final p in widget.initialProducts) {
      add(p);
    }
  }

  void add(Json product) {
    if (_lines.any((l) => l.product['id'] == product['id'])) return;
    final c = object(product['catalog']);
    final min = (c['minOrderQty'] as num?)?.toInt() ?? 1,
        multiple = (c['orderMultiple'] as num?)?.toInt() ?? 1;
    _lines.add(
      _OrderLine(
        product,
        '${((min + multiple - 1) ~/ multiple) * multiple}',
        textOf(product['supplyPrice'] ?? '0'),
      ),
    );
  }

  @override
  void dispose() {
    _code.dispose();
    _orderDate.dispose();
    _delivery.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  Money get sum {
    var total = Money.zero;
    for (final line in _lines) {
      try {
        total =
            total +
            Money.parse(line.price.text).times(quantityOf(line.quantity.text));
      } on FormatException {
        /* Incomplete input has no subtotal. */
      }
    }
    return total;
  }

  @override
  Widget build(BuildContext viewContext) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.order == null ? 'Tạo đề nghị mua' : 'Sửa đề nghị mua',
        ),
      ),
      body: Form(
        key: _form,
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DateField(_delivery, 'Ngày giao dự kiến', required: true),
              ListTile(
                title: Text(
                  _supplier == null
                      ? 'Chọn nhà cung cấp *'
                      : textOf(_supplier!['name']),
                ),
                trailing: const Icon(Icons.search),
                onTap: () async {
                  final selected = await openCommerce<Json>(
                    context,
                    RecordPicker(
                      title: 'Chọn NCC đang hợp tác',
                      load: widget.api.suppliers,
                      extra: const {'isActive': 'true'},
                      label: (s) => '${s['name']} · ${s['phone'] ?? ''}',
                    ),
                  );
                  if (selected == null ||
                      !mounted ||
                      selected['id'] == _supplier?['id']) {
                    return;
                  }
                  if (_lines.isNotEmpty &&
                      !await confirmCommerce(
                        context,
                        'Đổi nhà cung cấp?',
                        'Các SKU đã chọn sẽ được bỏ để chọn lại theo NCC mới.',
                      )) {
                    return;
                  }
                  if (mounted) {
                    setState(() {
                      _supplier = selected;
                      for (final l in _lines) {
                        l.dispose();
                      }
                      _lines.clear();
                    });
                  }
                },
              ),
              OutlinedButton.icon(
                onPressed: _supplier == null
                    ? null
                    : () async {
                        final p = await openCommerce<Json>(
                          context,
                          RecordPicker(
                            title: 'Chọn SKU nhà cung cấp',
                            enabled: (p) =>
                                p['isActive'] == true &&
                                object(p['catalog'])['isActive'] == true,
                            load: (q) => widget.api.products(
                              textOf(_supplier!['id']),
                              q,
                            ),
                            extra: const {
                              'isActive': 'true',
                              'kind': 'catalog',
                            },
                            label: (p) =>
                                '${p['sku']} · ${p['productName']} · ${moneyLabel(p['supplyPrice'])}',
                          ),
                        );
                        if (p != null && mounted) setState(() => add(p));
                      },
                icon: const Icon(Icons.add),
                label: const Text('Thêm sản phẩm'),
              ),
              for (final line in _lines)
                CommerceCard(
                  title:
                      '${line.product['sku']} · ${line.product['productName']}',
                  children: [
                    CommerceField(
                      line.quantity,
                      'Số lượng đặt',
                      integer: true,
                      required: true,
                      onChanged: (_) => setState(() {}),
                    ),
                    CommerceField(
                      line.price,
                      'Đơn giá',
                      money: true,
                      required: true,
                      onChanged: (_) => setState(() {}),
                    ),
                    if (line.product['catalog'] != null)
                      Text(
                        'Tối thiểu ${object(line.product['catalog'])['minOrderQty']} · Bội số ${object(line.product['catalog'])['orderMultiple']}',
                      ),
                    TextButton(
                      onPressed: () => setState(() {
                        _lines.remove(line);
                        line.dispose();
                      }),
                      child: const Text('Bỏ dòng'),
                    ),
                  ],
                ),
              InfoRow('Tổng đặt mua', moneyLabel(sum.toString())),
              const Text(
                'Đề nghị mua cần chủ cửa hàng duyệt trước khi nhận hàng. Chưa tăng tồn kho hoặc công nợ.',
              ),
              ErrorNotice(actionError),
              if (actionError != null)
                Text(
                  'Nếu mất kết nối khi lưu, tra mã ${_code.text} trong danh sách đơn trước khi thử lại.',
                ),
              FilledButton(
                onPressed: () => act(() async {
                  if (!_form.currentState!.validate()) return;
                  if (_supplier == null ||
                      _lines.isEmpty ||
                      _lines.length > 500) {
                    throw const FormatException(
                      'Chọn NCC và từ 1 đến 500 SKU.',
                    );
                  }
                  validateDay(_orderDate.text);
                  validateDay(_delivery.text);
                  if (widget.order == null &&
                      _orderDate.text.compareTo(shopToday()) < 0) {
                    throw const FormatException(
                      'Ngày đặt không được trước hôm nay.',
                    );
                  }
                  if (_delivery.text.compareTo(_orderDate.text) < 0) {
                    throw const FormatException(
                      'Ngày giao không được trước ngày đặt.',
                    );
                  }
                  final items = <Json>[];
                  for (final l in _lines) {
                    final qty = quantityOf(l.quantity.text),
                        c = object(l.product['catalog']);
                    if (qty < ((c['minOrderQty'] as num?)?.toInt() ?? 1) ||
                        qty % ((c['orderMultiple'] as num?)?.toInt() ?? 1) !=
                            0) {
                      throw const FormatException(
                        'Số lượng phải đạt tối thiểu và đúng bội số đặt của NCC.',
                      );
                    }
                    items.add({
                      'variantId': l.product['id'],
                      'orderedQty': qty,
                      'unitPrice': Money.parse(l.price.text).toString(),
                    });
                  }
                  final saved = await widget.api.saveOrder({
                    'poCode': _code.text,
                    'supplierId': _supplier!['id'],
                    'orderDate': _orderDate.text,
                    'expectedDeliveryDate': _delivery.text,
                    'items': items,
                  }, id: widget.order?['id']);
                  if (mounted) Navigator.pop(context, textOf(saved['id']));
                }),
                child: Text(busy ? 'Đang lưu…' : 'Lưu đề nghị mua'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
