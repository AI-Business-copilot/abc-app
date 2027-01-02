import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/support/commerce_permissions.dart';
import 'package:abc_app/features/commerce/widgets/commerce_list.dart';
import 'package:abc_app/features/sales/services/sales_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/permission_gate.dart';
import '../../auth/services/auth_service.dart';
import 'sale_detail_screen.dart';
import 'sale_editor_screen.dart';
import 'sale_receipt.dart';
import '../../payments/bank_settings_screen.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});
  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final api = SalesService();
  int revision = 0;
  @override
  Widget build(BuildContext viewContext) {
    if (!AuthService.hasPermission('orders.read')) {
      return const PermissionDeniedView(
        message: 'Bán hàng cần quyền xem đơn bán.',
      );
    }
    return Column(
      children: [
        if (AuthService.isOwner)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () =>
                  openCommerce(context, BankSettingsScreen(api: api)),
              icon: const Icon(Icons.account_balance_outlined, size: 18),
              label: const Text('Ngân hàng nhận tiền'),
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => const SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: ReceiptSettings(),
              ),
            ),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: const Text('Cài đặt in'),
          ),
        ),
        Expanded(
          child: CommerceList(
            key: ValueKey(revision),
            load: api.orders,
            dates: false,
            statuses: const ['DRAFT', 'COMPLETED', 'CANCELLED'],
            header: canSaleWrite
                ? FilledButton.icon(
                    onPressed: () async {
                      await openCommerce(context, SaleEditorScreen(api: api));
                      if (mounted) setState(() => revision++);
                    },
                    icon: const Icon(Icons.point_of_sale),
                    label: const Text('Bán hàng tại quầy'),
                  )
                : null,
            tile: (o, reload) => Card(
              child: ListTile(
                title: Text('${o['orderCode']} · ${statusLabel(o['status'])}'),
                subtitle: Text(
                  '${object(o['customer'])['name'] ?? 'Khách vãng lai'} · ${dayOf(o['createdAt'])}\n${moneyLabel(o['totalNetAmount'])}',
                ),
                onTap: () async {
                  await openCommerce(
                    context,
                    SaleDetailScreen(api: api, id: textOf(o['id'])),
                  );
                  reload();
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
