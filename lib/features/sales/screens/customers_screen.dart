import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/support/commerce_permissions.dart';
import 'package:abc_app/features/commerce/widgets/commerce_list.dart';
import 'package:abc_app/features/sales/screens/customer_editor_screen.dart';
import 'package:abc_app/features/sales/services/sales_service.dart';
import 'package:material_ui/material_ui.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, required this.api, this.picking = false});
  final SalesService api;
  final bool picking;
  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  int revision = 0;
  @override
  Widget build(BuildContext viewContext) {
    final body = CommerceList(
      key: ValueKey(revision),
      dates: false,
      load: widget.api.customers,
      header: canSaleWrite
          ? TextButton.icon(
              onPressed: () async {
                final saved = await openCommerce<Json>(
                  context,
                  CustomerEditor(api: widget.api),
                );
                if (!mounted) return;
                if (saved != null && widget.picking) {
                  Navigator.pop(context, saved);
                } else {
                  setState(() => revision++);
                }
              },
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Thêm khách hàng'),
            )
          : null,
      tile: (c, _) => ListTile(
        title: Text(textOf(c['name'])),
        subtitle: Text(textOf(c['phone'])),
        onTap: widget.picking ? () => Navigator.pop(context, c) : null,
      ),
    );
    return widget.picking
        ? Scaffold(
            appBar: AppBar(title: const Text('Chọn khách hàng')),
            body: body,
          )
        : body;
  }
}
