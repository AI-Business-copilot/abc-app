import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import '../models/invoice_models.dart';

/// Màu tương ứng với trạng thái hóa đơn, dùng chung cho danh sách và chi tiết.
Color invoiceStatusColor(String status) {
  return switch (status.toUpperCase()) {
    'COMPLETED' => AppTheme.success,
    'CANCELLED' => AppTheme.danger,
    'DRAFT' => AppTheme.warning,
    _ => AppTheme.muted,
  };
}

/// Nhãn trạng thái hóa đơn (Hoàn tất / Nháp / Đã hủy).
class InvoiceStatusBadge extends StatelessWidget {
  final String status;

  const InvoiceStatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = invoiceStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        invoiceStatusLabel(status),
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}
