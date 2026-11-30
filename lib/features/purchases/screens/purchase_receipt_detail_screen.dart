import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/support/commerce_permissions.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/remote_detail.dart';
import 'package:abc_app/features/purchases/screens/purchase_order_detail_screen.dart';
import 'package:abc_app/features/purchases/screens/supplier_payment_screen.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:flutter/material.dart';

class PurchaseReceiptDetail extends StatelessWidget {
  const PurchaseReceiptDetail({super.key, required this.api, required this.id});
  final PurchasesService api;
  final String id;
  @override
  Widget build(BuildContext context) => RemoteDetail(
    title: 'Chi tiết phiếu nhận',
    load: () => api.receipt(id),
    builder: (r, reload) => ListView(
      padding: const EdgeInsets.all(12),
      children: [
        CommerceCard(
          title: textOf(r['receiptCode']),
          children: [
            InfoRow('Nhà cung cấp', object(r['supplier'])['name']),
            InfoRow('Ngày nhận', r['receivedAt']),
            InfoRow('Trạng thái', statusLabel(r['status'])),
            InfoRow('Tổng tiền hàng', moneyLabel(r['totalAmount'])),
            InfoRow('Đã trả NCC', moneyLabel(r['paidAmount'])),
            InfoRow('Còn nợ', moneyLabel(r['debtAmount'])),
            if (r['poId'] != null)
              TextButton(
                onPressed: () => openCommerce(
                  context,
                  PurchaseOrderDetail(api: api, id: textOf(r['poId'])),
                ),
                child: Text('Đơn mua ${object(r['po'])['poCode'] ?? ''}'),
              ),
            if (canPurchaseWrite && r['status'] == 'RECEIVED') ...[
              if (Money.parse(
                    r['debtAmount'],
                    wholeDigits: 12,
                  ).compareTo(Money.zero) >
                  0)
                FilledButton(
                  onPressed: () async {
                    await openCommerce(
                      context,
                      SupplierPaymentScreen(api: api, receipt: r),
                    );
                    if (context.mounted) reload();
                  },
                  child: const Text('Thanh toán thêm NCC'),
                ),
            ],
            TextButton(
              onPressed: () => openCommerce(
                context,
                RemoteDetail(
                  title: 'Lịch sử thanh toán NCC',
                  load: () => api.payments(id),
                  builder: (history, _) => ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      InfoRow('Tổng đã trả', moneyLabel(history['paidAmount'])),
                      InfoRow(
                        'Đã ghi nhận',
                        moneyLabel(history['recordedPaymentAmount']),
                      ),
                      if (history['historyComplete'] != true)
                        Text(
                          'Lịch sử chưa đầy đủ. Phần đã trả chưa có giao dịch: ${moneyLabel(history['untrackedPaidAmount'])}',
                        ),
                      for (final item in records(history['items']))
                        ListTile(
                          title: Text(moneyLabel(item['amount'])),
                          subtitle: Text(
                            '${item['createdAt']} · ${object(item['createdByUser'])['fullName'] ?? ''}',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              child: const Text('Lịch sử các khoản chi'),
            ),
          ],
        ),
        CommerceCard(
          title: 'Hàng thực nhận',
          children: records(r['purchaseReceiptItems'])
              .map(
                (l) => ListTile(
                  title: Text(variantLabel(l)),
                  subtitle: Text(
                    '${l['receivedQty']} × ${moneyLabel(l['actualCost'])} = ${moneyLabel(l['subtotal'])}\n${object(l['lot'])['lotNumber'] ?? ''} ${dayOf(object(l['lot'])['expirationDate'])}',
                  ),
                ),
              )
              .toList(),
        ),
      ],
    ),
  );
}
