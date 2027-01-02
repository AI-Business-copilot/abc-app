import 'package:material_ui/material_ui.dart';
import '../../commerce/models/commerce_models.dart';
import '../../commerce/support/commerce_actions.dart';
import '../../commerce/support/commerce_formatters.dart';
import '../../commerce/support/commerce_permissions.dart';
import '../../commerce/widgets/commerce_display.dart';
import '../../commerce/widgets/commerce_list.dart';
import '../services/purchases_service.dart';
import 'receive_order_screen.dart';

/// All receiving entry points use the same preview, evidence and permission flow.
class CreatePurchaseReceiptScreen extends StatefulWidget {
  const CreatePurchaseReceiptScreen({super.key});
  @override
  State<CreatePurchaseReceiptScreen> createState() =>
      _CreatePurchaseReceiptScreenState();
}

class _CreatePurchaseReceiptScreenState
    extends State<CreatePurchaseReceiptScreen>
    with CommerceActions {
  final api = PurchasesService();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chọn đơn để nhận hàng')),
    body: !canPurchaseWrite
        ? const Center(
            child: Text('Bạn cần quyền nhận hàng và xem chứng từ mua.'),
          )
        : Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Chọn đơn đã được chủ cửa hàng duyệt. Kiểm đếm số thực nhận và chụp hoặc chọn ảnh giao nhận ở bước tiếp theo.',
                ),
              ),
              ErrorNotice(actionError),
              if (busy) const LinearProgressIndicator(),
              Expanded(
                child: CommerceList(
                  load: api.orders,
                  dates: false,
                  statuses: const ['ORDERED', 'PARTIALLY_RECEIVED'],
                  tile: (order, _) {
                    final receivable = [
                      'ORDERED',
                      'PARTIALLY_RECEIVED',
                    ].contains(order['status']);
                    return Card(
                      child: ListTile(
                        title: Text(textOf(order['poCode'])),
                        subtitle: Text(
                          '${object(order['supplier'])['name']} · ${statusLabel(order['status'])}',
                        ),
                        trailing: receivable
                            ? const Icon(Icons.chevron_right)
                            : null,
                        enabled: receivable && !busy,
                        onTap: () => act(() async {
                          final detail = await api.order(textOf(order['id']));
                          if (!context.mounted) return;
                          final received = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  ReceiveOrderScreen(api: api, order: detail),
                            ),
                          );
                          if (context.mounted && received == true) {
                            Navigator.pop(context, true);
                          }
                        }),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
  );
}
