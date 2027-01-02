import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/support/commerce_permissions.dart';
import 'package:abc_app/features/commerce/widgets/commerce_list.dart';
import 'package:abc_app/features/purchases/screens/purchase_order_detail_screen.dart';
import 'package:abc_app/features/purchases/screens/purchase_order_editor_screen.dart';
import 'package:abc_app/features/purchases/screens/purchase_receipt_detail_screen.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/permission_gate.dart';

class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});
  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  final api = PurchasesService();
  int revision = 0;
  @override
  Widget build(BuildContext viewContext) {
    if (!canPurchaseRead) {
      return const PermissionDeniedView(
        message: 'Mua hàng cần quyền xem kho và nhận hàng hoặc xem tài chính.',
      );
    }
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Đơn mua'),
              Tab(text: 'Phiếu nhận'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                CommerceList(
                  key: ValueKey(revision),
                  load: api.orders,
                  statuses: const [
                    'DRAFT',
                    'ORDERED',
                    'PARTIALLY_RECEIVED',
                    'COMPLETED',
                    'CLOSED_SHORT',
                    'CANCELLED',
                  ],
                  dates: false,
                  header: canPurchaseWrite
                      ? FilledButton.icon(
                          onPressed: () async {
                            final id = await openCommerce<String>(
                              context,
                              PurchaseOrderEditor(api: api),
                            );
                            if (!mounted) return;
                            setState(() => revision++);
                            if (id != null) {
                              await openCommerce(
                                context,
                                PurchaseOrderDetail(api: api, id: id),
                              );
                            }
                            if (mounted) setState(() => revision++);
                          },
                          icon: const Icon(Icons.add),
                          label: const Text('Tạo đơn mua'),
                        )
                      : null,
                  tile: (o, reload) => Card(
                    child: ListTile(
                      title: Text(
                        '${o['poCode']} · ${statusLabel(o['status'])}',
                      ),
                      subtitle: Text(
                        '${object(o['supplier'])['name']} · ${dayOf(o['orderDate'])}\nĐã nhận ${object(o['totals'])['receivedQty']}/${object(o['totals'])['orderedQty']} · ${moneyLabel(object(o['totals'])['orderedAmount'])}'
                        '${canPurchaseFinance ? '\nCòn nợ: ${moneyLabel(object(o['totals'])['debtAmount'])}' : ''}',
                      ),
                      isThreeLine: true,
                      onTap: () async {
                        await openCommerce(
                          context,
                          PurchaseOrderDetail(api: api, id: textOf(o['id'])),
                        );
                        reload();
                      },
                    ),
                  ),
                ),
                CommerceList(
                  load: api.receipts,
                  statuses: const ['RECEIVED', 'CANCELLED'],
                  dates: false,
                  tile: (r, reload) => Card(
                    child: ListTile(
                      title: Text(
                        '${r['receiptCode']} · ${statusLabel(r['status'])}',
                      ),
                      subtitle: Text(
                        '${object(r['supplier'])['name']} · ${dayOf(r['receivedAt'])}\nTiền hàng ${moneyLabel(r['totalAmount'])}'
                        '${canPurchaseFinance ? ' · Còn nợ ${moneyLabel(r['debtAmount'])}' : ''}',
                      ),
                      isThreeLine: true,
                      onTap: () async {
                        await openCommerce(
                          context,
                          PurchaseReceiptDetail(api: api, id: textOf(r['id'])),
                        );
                        reload();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
