import 'package:material_ui/material_ui.dart';
import '../../../core/widgets/collapsible_note_field.dart';
import '../../commerce/models/commerce_models.dart';
import '../../commerce/widgets/commerce_fields.dart';

class PurchaseDecisionDialog extends StatefulWidget {
  const PurchaseDecisionDialog({
    super.key,
    required this.order,
    required this.action,
  });
  final Json order;
  final String action;
  @override
  State<PurchaseDecisionDialog> createState() => _PurchaseDecisionDialogState();
}

class _PurchaseDecisionDialogState extends State<PurchaseDecisionDialog> {
  final due = TextEditingController(),
      note = TextEditingController();
  final form = GlobalKey<FormState>();
  String? _paymentPolicy;
  int? _maxPayments;
  bool get approve => widget.action == 'confirm';

  @override
  void initState() {
    super.initState();
    final supplier = object(widget.order['supplier']);
    final policy = textOf(supplier['paymentPolicy']);
    if (policy == 'FULL_ON_RECEIPT' || policy == 'INSTALLMENTS') {
      _paymentPolicy = policy;
    }
    final maximum = int.tryParse(textOf(supplier['maxPayments']));
    if (_paymentPolicy == 'INSTALLMENTS' &&
        maximum != null && maximum >= 1 && maximum <= 12) {
      _maxPayments = maximum;
    }
  }

  @override
  void dispose() {
    due.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      approve
          ? 'Duyệt đặt hàng'
          : widget.action == 'close'
          ? 'Đóng phần hàng chưa nhận'
          : 'Hủy đơn mua',
    ),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(textOf(widget.order['poCode'])),
            if (approve) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _paymentPolicy,
                isExpanded: true,
                itemHeight: null,
                menuMaxHeight: 280,
                decoration: const InputDecoration(
                  labelText: 'Thỏa thuận thanh toán *',
                ),
                hint: const Text('Chọn cách trả tiền'),
                items: const [
                  DropdownMenuItem(
                    value: 'FULL_ON_RECEIPT',
                    child: Text('Không giới hạn số lần trả'),
                  ),
                  DropdownMenuItem(
                    value: 'INSTALLMENTS',
                    child: Text('Giới hạn số lần trả'),
                  ),
                ],
                onChanged: (value) => setState(() {
                  _paymentPolicy = value;
                  if (value != 'INSTALLMENTS') _maxPayments = null;
                }),
                validator: (value) => value == null
                    ? 'Vui lòng chọn cách trả tiền trước khi duyệt đơn.'
                    : null,
              ),
              if (_paymentPolicy == 'INSTALLMENTS') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _maxPayments,
                  isExpanded: true,
                  menuMaxHeight: 280,
                  decoration: const InputDecoration(
                    labelText: 'Số lần trả tối đa / phiếu nhận *',
                  ),
                  hint: const Text('Chọn từ 1 đến 12 lần'),
                  items: List.generate(
                    12,
                    (index) => DropdownMenuItem(
                      value: index + 1,
                      child: Text('${index + 1} lần'),
                    ),
                  ),
                  onChanged: (value) => setState(() => _maxPayments = value),
                  validator: (value) => value == null || value < 1 || value > 12
                      ? 'Vui lòng chọn từ 1 đến 12 lần trả.'
                      : null,
                ),
              ],
              DateField(due, 'Hạn thanh toán (tùy chọn)'),
            ],
            if (approve)
              CollapsibleNoteField(
                controller: note,
                label: 'Ghi chú đặt hàng',
              )
            else
              CommerceField(note, 'Lý do', required: true, maxLength: 1000),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Quay lại'),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          Navigator.pop(context, <String, dynamic>{
            if (approve) ...{
              'expectedOrderFingerprint': widget.order['approvalFingerprint'],
              'paymentPolicy': _paymentPolicy,
              'maxPayments': _paymentPolicy == 'INSTALLMENTS'
                  ? _maxPayments
                  : null,
              if (due.text.trim().isNotEmpty) 'paymentDueDate': due.text.trim(),
              'supplierReference': note.text.trim(),
            } else
              'reason': note.text.trim(),
          });
        },
        child: Text(approve ? 'Duyệt đặt hàng' : 'Xác nhận'),
      ),
    ],
  );
}
