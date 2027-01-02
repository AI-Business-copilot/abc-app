import 'package:abc_app/features/commerce/support/commerce_actions.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/commerce_fields.dart';
import 'package:abc_app/features/sales/services/sales_service.dart';
import 'package:material_ui/material_ui.dart';

class CustomerEditor extends StatefulWidget {
  const CustomerEditor({super.key, required this.api});
  final SalesService api;
  @override
  State<CustomerEditor> createState() => _CustomerEditorState();
}

class _CustomerEditorState extends State<CustomerEditor> with CommerceActions {
  final _name = TextEditingController(), _phone = TextEditingController();
  final _form = GlobalKey<FormState>();
  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext viewContext) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Thêm khách hàng')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CommerceField(
              _name,
              'Tên khách hàng',
              required: true,
              maxLength: 150,
            ),
            CommerceField(
              _phone,
              'Số điện thoại',
              required: true,
              maxLength: 20,
            ),
            ErrorNotice(actionError),
            FilledButton(
              onPressed: busy
                  ? null
                  : () => act(() async {
                      if (!_form.currentState!.validate()) return;
                      final saved = await widget.api.createCustomer(
                        _name.text,
                        _phone.text,
                      );
                      if (mounted) Navigator.pop(context, saved);
                    }),
              child: const Text('Lưu khách hàng'),
            ),
          ],
        ),
      ),
    ),
  );
}
