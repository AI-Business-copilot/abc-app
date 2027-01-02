import 'package:material_ui/material_ui.dart';
import '../auth/services/auth_service.dart';
import '../commerce/models/commerce_models.dart';
import '../commerce/services/commerce_service.dart';
import '../commerce/support/commerce_actions.dart';
import '../commerce/support/commerce_formatters.dart';
import '../commerce/widgets/commerce_display.dart';

class BankSettingsScreen extends StatefulWidget {
  const BankSettingsScreen({super.key, this.api});
  final CommerceService? api;
  @override
  State<BankSettingsScreen> createState() => _BankSettingsScreenState();
}

class _BankSettingsScreenState extends State<BankSettingsScreen>
    with CommerceActions {
  late final api = widget.api ?? CommerceService();
  final number = TextEditingController(), name = TextEditingController();
  final form = GlobalKey<FormState>();
  List<Json> banks = [];
  String? bin;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    if (AuthService.isOwner) load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      actionError = null;
    });
    try {
      final data = await api.read('/businesses/payment-settings');
      if (!mounted) return;
      final account = object(data['account']);
      setState(() {
        banks = records(data['banks']);
        bin = account['bankBin'] as String?;
        number.text = textOf(account['accountNumber']);
        name.text = textOf(account['accountName']);
      });
    } catch (e) {
      if (mounted) setState(() => actionError = errorLabel(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    number.dispose();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ngân hàng nhận tiền')),
    body: !AuthService.isOwner
        ? const Center(
            child: Text('Chỉ chủ cửa hàng được quản lý ngân hàng nhận tiền.'),
          )
        : loading
        ? const Center(child: CircularProgressIndicator())
        : Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Tài khoản nhận chuyển khoản của cửa hàng',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Nhập đúng tài khoản nhận tiền. Hệ thống kiểm tra tài khoản khi tạo mã QR thanh toán.',
                ),
                const SizedBox(height: 24),
                DropdownButtonFormField<String>(
                  initialValue: bin,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ngân hàng'),
                  items: banks
                      .map(
                        (b) => DropdownMenuItem(
                          value: textOf(b['bin']),
                          child: Text(
                            textOf(b['name']),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: busy ? null : (v) => setState(() => bin = v),
                  validator: (v) => v == null ? 'Chọn ngân hàng' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: number,
                  enabled: !busy,
                  maxLength: 19,
                  decoration: const InputDecoration(labelText: 'Số tài khoản'),
                  validator: (v) =>
                      RegExp(r'^[A-Za-z0-9]{1,19}$').hasMatch((v ?? '').trim())
                      ? null
                      : 'Nhập số tài khoản hợp lệ',
                ),
                TextFormField(
                  controller: name,
                  enabled: !busy,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Tên chủ tài khoản',
                  ),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Nhập tên chủ tài khoản'
                      : null,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Mã QR mới dùng tài khoản này. Các đơn đã tạo mã QR giữ nguyên tài khoản nhận tiền.',
                ),
                ErrorNotice(actionError),
                if (banks.isEmpty)
                  TextButton(
                    onPressed: load,
                    child: const Text('Tải lại danh sách ngân hàng'),
                  ),
                FilledButton.icon(
                  onPressed: busy || banks.isEmpty
                      ? null
                      : () async {
                          if (!form.currentState!.validate()) return;
                          await act(() async {
                            await api.write('/businesses/payment-settings', {
                              'bankBin': bin,
                              'accountNumber': number.text.trim(),
                              'accountName': name.text.trim().toUpperCase(),
                            }, 'PUT');
                            if (context.mounted) Navigator.pop(context, true);
                          });
                        },
                  icon: const Icon(Icons.save_outlined),
                  label: Text(busy ? 'Đang lưu…' : 'Lưu tài khoản nhận tiền'),
                ),
              ],
            ),
          ),
  );
}
