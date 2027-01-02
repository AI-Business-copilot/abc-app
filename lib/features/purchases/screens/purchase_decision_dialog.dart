import 'package:material_ui/material_ui.dart';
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
  final terms = TextEditingController(),
      due = TextEditingController(),
      note = TextEditingController();
  final form = GlobalKey<FormState>();
  bool get approve => widget.action == 'confirm';
  @override
  void initState() {
    super.initState();
    terms.text = textOf(object(widget.order['supplier'])['paymentTerms']);
  }

  @override
  void dispose() {
    terms.dispose();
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
            Text(
              approve
                  ? 'Xác nhận đã kiểm tra SKU, số lượng và giá trên đơn ${widget.order['poCode']}.'
                  : 'Thao tác được lưu trong lịch sử đơn ${widget.order['poCode']}.',
            ),
            if (approve) ...[
              CommerceField(terms, 'Thỏa thuận thanh toán', maxLength: 1000),
              DateField(due, 'Hạn thanh toán (tùy chọn)'),
              const Text(
                'Để trống để dùng điều khoản và số ngày thanh toán mặc định của nhà cung cấp.',
              ),
            ],
            CommerceField(
              note,
              approve ? 'Ghi chú đặt hàng (tùy chọn)' : 'Lý do',
              required: !approve,
              maxLength: 1000,
            ),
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
              if (terms.text.trim().isNotEmpty)
                'paymentTerms': terms.text.trim(),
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
