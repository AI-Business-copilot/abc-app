import 'package:intl/intl.dart';

/// Định dạng tiền từ chuỗi decimal của API mà không đưa qua double.
/// API của dự án trả tiền dạng "100000.00", không dùng float.
String formatDecimalMoney(Object? value) {
  if (value == null) return '—';
  final raw = value.toString().trim();
  if (raw.isEmpty) return '—';

  final negative = raw.startsWith('-');
  final unsigned = negative ? raw.substring(1) : raw;
  final parts = unsigned.split('.');
  final whole = int.tryParse(parts.first) ?? 0;
  final cents = parts.length > 1 ? parts[1].padRight(2, '0').substring(0, 2) : '00';
  final formatted = NumberFormat.decimalPattern('vi_VN').format(whole);
  final suffix = cents == '00' ? '' : ',$cents';
  return '${negative ? '-' : ''}$formatted$suffix đ';
}

/// Đổi chuỗi decimal của API sang số cents để cộng/trừ chính xác, không qua double.
/// Giá trị không đọc được trả 0 thay vì ném lỗi, vì đây là số liệu hiển thị.
int decimalMoneyToCents(Object? value) {
  if (value == null) return 0;
  var raw = value.toString().trim();
  if (raw.isEmpty) return 0;
  final negative = raw.startsWith('-');
  if (negative || raw.startsWith('+')) raw = raw.substring(1);

  final parts = raw.split('.');
  final whole = int.tryParse(parts.first.isEmpty ? '0' : parts.first) ?? 0;
  final fractionRaw = parts.length > 1 ? parts[1] : '';
  final fraction = int.tryParse(fractionRaw.padRight(2, '0').substring(0, 2)) ?? 0;
  final cents = whole * 100 + fraction;
  return negative ? -cents : cents;
}

/// Ngược lại của [decimalMoneyToCents]: trả chuỗi decimal 2 chữ số lẻ đúng chuẩn API.
String centsToDecimalMoney(int cents) {
  final negative = cents < 0;
  final absolute = cents.abs();
  final whole = absolute ~/ 100;
  final fraction = absolute % 100;
  return '${negative ? '-' : ''}$whole.${fraction.toString().padLeft(2, '0')}';
}

/// Cộng nhiều chuỗi decimal của API thành một chuỗi decimal 2 chữ số lẻ.
String sumDecimalMoney(Iterable<Object?> values) {
  var cents = 0;
  for (final value in values) {
    cents += decimalMoneyToCents(value);
  }
  return centsToDecimalMoney(cents);
}
