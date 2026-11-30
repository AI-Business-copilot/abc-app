import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_actions.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/support/commerce_permissions.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/remote_detail.dart';
import 'package:abc_app/features/purchases/screens/purchase_receipt_detail_screen.dart';
import 'package:abc_app/features/purchases/screens/receive_order_screen.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:flutter/material.dart';

class PurchaseOrderDetail extends StatelessWidget {
  const PurchaseOrderDetail({super.key, required this.api, required this.id});
  final PurchasesService api;
  final String id;
  @override
  Widget build(BuildContext context) => RemoteDetail(
    title: 'Chi tiết đơn đặt mua',
    load: () => api.order(id),
    builder: (order, reload) =>
        _OrderView(api: api, order: order, reload: reload),
  );
}

class _OrderView extends StatefulWidget {
  const _OrderView({
    required this.api,
    required this.order,
    required this.reload,
  });
  final PurchasesService api;
  final Json order;
  final VoidCallback reload;
  @override
  State<_OrderView> createState() => _OrderViewState();
}

class _OrderViewState extends State<_OrderView> with CommerceActions {
  Future<void> operation(String action, String title, String message) async {
    if (!await confirmCommerce(context, title, message)) return;
    await act(() async {
      await widget.api.orderAction(textOf(widget.order['id']), action);
      if (mounted) widget.reload();
    });
  }

  @override
  Widget build(BuildContext viewContext) {
    final o = widget.order, totals = object(o['totals']);
    final receipts = records(o['purchaseReceipts']);
    final status = o['status'];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        CommerceCard(
          title: textOf(o['poCode']),
          children: [
            InfoRow('Nhà cung cấp', object(o['supplier'])['name']),
            InfoRow('Trạng thái', statusLabel(status)),
            InfoRow(
              'Ngày đặt / giao dự kiến',
              '${dayOf(o['orderDate'])} / ${dayOf(o['expectedDeliveryDate'])}',
            ),
            InfoRow(
              'Số lượng nhận / đặt',
              '${totals['receivedQty']} / ${totals['orderedQty']}',
            ),
            for (final e in {
              'orderedAmount': 'Giá trị đặt',
              'receivedAmount': 'Đã nhận',
              'paidAmount': 'Đã trả',
              'debtAmount': 'Còn nợ',
            }.entries)
              InfoRow(e.value, moneyLabel(totals[e.key])),
          ],
        ),
        if (canPurchaseWrite) ...[
          if (status == 'DRAFT')
            FilledButton(
              onPressed: busy
                  ? null
                  : () => operation(
                      'confirm',
                      'Xác nhận đặt mua?',
                      'Chuyển đơn nháp thành đơn đặt mua chính thức sau khi đã kiểm tra SKU, số lượng và giá.',
                    ),
              child: const Text('Xác nhận đặt hàng'),
            ),
          if (['ORDERED', 'PARTIALLY_RECEIVED'].contains(status))
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      await openCommerce(
                        context,
                        ReceiveOrderScreen(api: widget.api, order: o),
                      );
                      if (mounted) widget.reload();
                    },
              child: const Text('Nhận hàng'),
            ),
          if (['DRAFT', 'ORDERED'].contains(status) && receipts.isEmpty)
            TextButton(
              onPressed: busy
                  ? null
                  : () => operation(
                      'cancel',
                      'Hủy đơn đặt mua?',
                      'Đơn sẽ không thể nhận hàng sau khi hủy.',
                    ),
              child: const Text('Hủy đơn'),
            ),
        ],
        ErrorNotice(actionError),
        CommerceCard(
          title: 'Hàng đặt mua',
          children: records(o['purchaseOrderItems'])
              .map(
                (l) => ListTile(
                  title: Text(variantLabel(l)),
                  subtitle: Text(
                    'Đặt ${l['orderedQty']} · Nhận ${l['receivedQty']} · Còn ${l['remainingQty']}\n${moneyLabel(l['unitPrice'])} / đơn vị',
                  ),
                ),
              )
              .toList(),
        ),
        CommerceCard(
          title: 'Các đợt nhận & thanh toán',
          children: [
            if (receipts.isEmpty) const Text('Chưa có phiếu nhận.'),
            ...receipts.map(
              (r) => ListTile(
                title: Text(
                  '${r['receiptCode']} · ${statusLabel(r['status'])}',
                ),
                subtitle: Text(
                  'Tiền hàng ${moneyLabel(r['totalAmount'])}\nĐã trả ${moneyLabel(r['paidAmount'])} · Nợ ${moneyLabel(r['debtAmount'])}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await openCommerce(
                    context,
                    PurchaseReceiptDetail(api: widget.api, id: textOf(r['id'])),
                  );
                  if (mounted) widget.reload();
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
