import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:intl/intl.dart';

String moneyLabel(Object? value) {
  final parsed = num.tryParse(textOf(value));
  return parsed == null
      ? '—'
      : '${NumberFormat('#,##0.##', 'vi_VN').format(parsed)} đ';
}

String statusLabel(Object? value) =>
    const {
      'DRAFT': 'Nháp',
      'ORDERED': 'Đã đặt',
      'PARTIALLY_RECEIVED': 'Nhận một phần',
      'COMPLETED': 'Hoàn tất',
      'CLOSED_SHORT': 'Đóng thiếu',
      'CANCELLED': 'Đã hủy',
      'RECEIVED': 'Đã nhận',
      'OPEN': 'Đang mở',
    }[value] ??
    textOf(value);
String errorLabel(Object error) =>
    error is FormatException ? error.message : apiErrorMessage(error);
