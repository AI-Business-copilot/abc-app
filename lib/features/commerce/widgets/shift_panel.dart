import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/services/commerce_service.dart';
import 'package:abc_app/features/commerce/support/commerce_actions.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_permissions.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/commerce_fields.dart';
import 'package:material_ui/material_ui.dart';

class ShiftPanel extends StatefulWidget {
  const ShiftPanel({super.key, required this.service, required this.domain});
  final CommerceService service;
  final String domain;
  @override
  State<ShiftPanel> createState() => _ShiftPanelState();
}

class _ShiftPanelState extends State<ShiftPanel> with CommerceActions {
  final _opening = TextEditingController(text: '0');
  late Future<Json?> _future;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() => setState(() {
    _future = widget.service.shift(widget.domain);
  });
  @override
  void dispose() {
    _opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CommerceCard(
    title: 'Thanh toán',
    children: [
      FutureBuilder<Json?>(
        future: _future,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (s.hasError) {
            return Column(
              children: [
                ErrorNotice(errorLabel(s.error!)),
                TextButton(onPressed: reload, child: const Text('Thử lại')),
              ],
            );
          }
          final shift = s.data;
          if (shift != null) {
            return Column(
              children: [
                const Row(
                  children: [
                    Icon(Icons.check_circle_outline, size: 18),
                    SizedBox(width: 8),
                    Expanded(child: Text('Đã mở ca · Sẵn sàng thanh toán')),
                  ],
                ),
                if (dayOf(shift['openedAt']).compareTo(shopToday()) < 0)
                  const Text(
                    'Ca được mở từ ngày trước. Kiểm tra ca trước khi tiếp tục.',
                  ),
              ],
            );
          }
          return Column(
            children: [
              const Text('Mở ca một lần trước khi thu / trả tiền.'),
              if (widget.domain == 'sales'
                  ? canSaleWrite
                  : canPurchaseWrite) ...[
                CommerceField(_opening, 'Tiền đầu ca', money: true),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => act(() async {
                          await widget.service.openShift(
                            widget.domain,
                            _opening.text,
                          );
                          reload();
                        }),
                  child: const Text('Mở ca'),
                ),
              ],
            ],
          );
        },
      ),
      ErrorNotice(actionError),
    ],
  );
}
