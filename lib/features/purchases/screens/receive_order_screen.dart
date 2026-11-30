import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_actions.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/commerce_fields.dart';
import 'package:abc_app/features/commerce/widgets/shift_panel.dart';
import 'package:abc_app/features/purchases/screens/purchase_receipt_detail_screen.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:flutter/material.dart';

class ReceiveOrderScreen extends StatefulWidget {
  const ReceiveOrderScreen({super.key, required this.api, required this.order});
  final PurchasesService api;
  final Json order;
  @override
  State<ReceiveOrderScreen> createState() => _ReceiveOrderScreenState();
}

class _ReceiveRow {
  _ReceiveRow(this.item)
    : qty = TextEditingController(text: '0'),
      price = TextEditingController(text: textOf(item['unitPrice']));
  final Json item;
  final TextEditingController qty,
      price,
      lot = TextEditingController(),
      expiry = TextEditingController(),
      manufacturing = TextEditingController();
  void dispose() {
    for (final c in [qty, price, lot, expiry, manufacturing]) {
      c.dispose();
    }
  }

  ReceiveLine get input => ReceiveLine(
    poItemId: textOf(item['id']),
    qty: qty.text,
    price: price.text,
    lot: lot.text,
    expiration: expiry.text,
    manufacturing: manufacturing.text,
  );
}

class _ReceiveOrderScreenState extends State<ReceiveOrderScreen>
    with CommerceActions {
  final _code = TextEditingController(text: documentCode('PR')),
      _paid = TextEditingController(text: '0');
  final List<_ReceiveRow> _lines = [];
  Json? _draft;
  bool _uncertain = false;
  @override
  void initState() {
    super.initState();
    for (final item in records(
      widget.order['purchaseOrderItems'],
    ).where((i) => (i['remainingQty'] as num) > 0)) {
      _lines.add(_ReceiveRow(item));
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _paid.dispose();
    for (final row in _lines) {
      row.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext viewContext) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: Text('Nhận hàng · ${widget.order['poCode']}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Nhập số thực nhận. Để 0 cho hàng chưa giao.'),
          ErrorNotice(actionError),
          if (_uncertain) ...[
            Text(
              'Chưa xác định được kết quả nhận hàng. Tra mã ${_code.text} trong danh sách phiếu trước khi thử lại.',
            ),
            TextButton(
              onPressed: () async {
                await act(() async {
                  final page = await widget.api.receipts({
                    'search': _code.text,
                    'poId': widget.order['id'],
                    'pageSize': 100,
                  });
                  final matches = page.items.where(
                    (r) => r['receiptCode'] == _code.text,
                  );
                  if (matches.isEmpty) {
                    if (mounted) {
                      setState(() {
                        _uncertain = false;
                        _draft = null;
                        actionError =
                            'Chưa tìm thấy phiếu. Kiểm tra lại đơn và kho trước khi lập lại.';
                      });
                    }
                  } else if (mounted) {
                    await openCommerce(
                      context,
                      PurchaseReceiptDetail(
                        api: widget.api,
                        id: textOf(matches.first['id']),
                      ),
                    );
                    if (mounted) Navigator.pop(context, true);
                  }
                });
              },
              child: const Text('Tra cứu kết quả theo mã phiếu'),
            ),
          ],
          if (_draft == null)
            AbsorbPointer(
              absorbing: busy || _uncertain,
              child: Column(
                children: [
                  TextButton.icon(
                    onPressed: () => setState(() {
                      for (final row in _lines) {
                        row.qty.text = textOf(row.item['remainingQty']);
                      }
                    }),
                    icon: const Icon(Icons.done_all),
                    label: const Text('Điền đủ số lượng còn lại'),
                  ),
                  for (final row in _lines)
                    CommerceCard(
                      title: variantLabel(row.item),
                      children: [
                        Text('Còn thiếu ${row.item['remainingQty']}'),
                        CommerceField(
                          row.qty,
                          'Số thực nhận (0 nếu chưa giao)',
                        ),
                        CommerceField(
                          row.price,
                          'Giá nhận thực tế',
                          money: true,
                        ),
                        if (object(
                              object(row.item['variant'])['template'],
                            )['hasLotTracking'] ==
                            true) ...[
                          CommerceField(row.lot, 'Số lô', maxLength: 100),
                          DateField(row.expiry, 'Hạn sử dụng'),
                        ],
                        TextButton(
                          onPressed: () => setState(() {
                            _lines.remove(row);
                            row.dispose();
                          }),
                          child: const Text('Bỏ dòng'),
                        ),
                      ],
                    ),
                  CommerceField(
                    _paid,
                    'Trả NCC ngay (để 0 nếu trả sau)',
                    money: true,
                    onChanged: (_) => setState(() {}),
                  ),
                  if ((num.tryParse(_paid.text) ?? 0) > 0)
                    ShiftPanel(service: widget.api, domain: 'purchases'),
                  FilledButton(
                    onPressed: () => act(() async {
                      final body = buildReceiptPayload(
                        widget.order,
                        _code.text,
                        _paid.text,
                        _lines.map((l) => l.input).toList(),
                      );
                      final draft = await widget.api.previewReceipt(
                        textOf(widget.order['id']),
                        body,
                      );
                      if (mounted) setState(() => _draft = draft);
                    }),
                    child: const Text('Xem trước phiếu nhận'),
                  ),
                ],
              ),
            ),
          if (_draft != null)
            CommerceCard(
              title: 'Kiểm tra phiếu nhận trước khi nhập kho',
              children: [
                InfoRow('Mã phiếu', _code.text),
                InfoRow('Tiền hàng', moneyLabel(_draft!['totalAmount'])),
                InfoRow(
                  'Trả ngay',
                  moneyLabel(object(_draft!['receipt'])['paidAmount']),
                ),
                InfoRow('Còn nợ', moneyLabel(_draft!['debtAmount'])),
                for (final item in records(object(_draft!['receipt'])['items']))
                  InfoRow(
                    'Nhận ${item['receivedQty']} · ${item['lotNumber'] ?? ''}',
                    moneyLabel(item['actualCost']),
                  ),
                TextButton(
                  onPressed: busy || _uncertain
                      ? null
                      : () => setState(() => _draft = null),
                  child: const Text('Quay lại kiểm đếm'),
                ),
                FilledButton(
                  onPressed: busy || _uncertain
                      ? null
                      : () => act(() async {
                          final expiry = DateTime.tryParse(
                            textOf(_draft!['expiresAt']),
                          );
                          if (expiry == null ||
                              !DateTime.now().isBefore(expiry)) {
                            setState(() => _draft = null);
                            throw const FormatException(
                              'Bản nháp hết hạn. Hãy xem trước lại.',
                            );
                          }
                          // No automatic retry: a disconnected confirmation may already have committed.
                          try {
                            await widget.api.confirmReceipt(
                              textOf(widget.order['id']),
                              textOf(_draft!['draftToken']),
                            );
                          } catch (_) {
                            if (mounted) setState(() => _uncertain = true);
                            rethrow;
                          }
                          if (mounted) Navigator.pop(context, true);
                        }),
                  child: const Text('Xác nhận nhập kho & thanh toán'),
                ),
              ],
            ),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
    ),
  );
}
