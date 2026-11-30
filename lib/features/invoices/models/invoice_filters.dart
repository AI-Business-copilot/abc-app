import 'package:intl/intl.dart';

/// Bộ lọc thời gian cho danh sách hóa đơn.
enum InvoiceTimeRange { all, today, week, month, quarter, year, season, custom }

/// Bốn mùa dùng cho bộ lọc "Mùa".
/// Mùa đông vắt qua năm nên [seasonRange] xử lý riêng.
enum InvoiceSeason { spring, summer, autumn, winter }

extension InvoiceSeasonLabel on InvoiceSeason {
  String get label => switch (this) {
        InvoiceSeason.spring => 'Mùa Xuân',
        InvoiceSeason.summer => 'Mùa Hạ',
        InvoiceSeason.autumn => 'Mùa Thu',
        InvoiceSeason.winter => 'Mùa Đông',
      };

  /// Khoảng tháng hiển thị trong menu chọn mùa, ví dụ "tháng 2 – 4".
  String get monthsLabel => switch (this) {
        InvoiceSeason.spring => 'tháng 2 – 4',
        InvoiceSeason.summer => 'tháng 5 – 7',
        InvoiceSeason.autumn => 'tháng 8 – 10',
        InvoiceSeason.winter => 'tháng 11 – 1',
      };
}

/// Khoảng ngày đã quy đổi, bao gồm cả hai đầu, theo ngày địa phương.
class InvoiceDateRange {
  final DateTime? from;
  final DateTime? to;

  /// Nhãn hiển thị trên chip lọc, ví dụ "Hôm nay" hoặc "01/11/2026 – 12/11/2026".
  final String label;

  const InvoiceDateRange({this.from, this.to, required this.label});

  static const all = InvoiceDateRange(label: 'Tất cả');

  static final DateFormat _apiDay = DateFormat('yyyy-MM-dd');
  static final DateFormat _display = DateFormat('dd/MM/yyyy');

  bool get hasRange => from != null || to != null;

  /// Kiểm tra một mốc thời gian có nằm trong khoảng đã chọn hay không.
  /// So sánh theo ngày địa phương để khớp với cách backend lọc `from`/`to`.
  bool containsDate(DateTime value) {
    final day = DateTime(value.year, value.month, value.day);
    if (from != null && day.isBefore(DateTime(from!.year, from!.month, from!.day))) {
      return false;
    }
    if (to != null && day.isAfter(DateTime(to!.year, to!.month, to!.day))) {
      return false;
    }
    return true;
  }

  /// Tham số `from` gửi API (yyyy-MM-dd), null khi không lọc.
  String? get fromParam => from == null ? null : _apiDay.format(from!);

  /// Tham số `to` gửi API (yyyy-MM-dd), null khi không lọc.
  String? get toParam => to == null ? null : _apiDay.format(to!);

  /// Mô tả ngắn dùng ở dòng phụ, ví dụ "01/11/2026 – 12/11/2026".
  String get rangeText {
    if (from == null && to == null) return 'Toàn bộ thời gian';
    if (from == null) return 'Đến ${_display.format(to!)}';
    if (to == null) return 'Từ ${_display.format(from!)}';
    return '${_display.format(from!)} – ${_display.format(to!)}';
  }

  @override
  bool operator ==(Object other) =>
      other is InvoiceDateRange && other.from == from && other.to == to && other.label == label;

  @override
  int get hashCode => Object.hash(from, to, label);
}

DateTime _dayStart(DateTime value) => DateTime(value.year, value.month, value.day);

/// Khoảng ngày của một mùa trong một năm.
/// Xuân 2–4, Hạ 5–7, Thu 8–10, Đông 11–1 (sang năm sau).
({DateTime from, DateTime to}) seasonRange(InvoiceSeason season, int year) {
  switch (season) {
    case InvoiceSeason.spring:
      return (from: DateTime(year, 2, 1), to: DateTime(year, 4, 30));
    case InvoiceSeason.summer:
      return (from: DateTime(year, 5, 1), to: DateTime(year, 7, 31));
    case InvoiceSeason.autumn:
      return (from: DateTime(year, 8, 1), to: DateTime(year, 10, 31));
    case InvoiceSeason.winter:
      // Tháng 1 vẫn thuộc mùa đông bắt đầu từ tháng 11 năm trước.
      final startYear = year;
      return (from: DateTime(startYear, 11, 1), to: DateTime(startYear + 1, 1, 31));
  }
}

/// Mùa đang chứa ngày [now].
InvoiceSeason currentSeason(DateTime now) {
  final month = now.month;
  if (month >= 2 && month <= 4) return InvoiceSeason.spring;
  if (month >= 5 && month <= 7) return InvoiceSeason.summer;
  if (month >= 8 && month <= 10) return InvoiceSeason.autumn;
  return InvoiceSeason.winter;
}

/// Năm bắt đầu của "năm mùa" đang chứa [now].
/// Tháng 1 vẫn thuộc mùa đông bắt đầu từ tháng 11 năm trước.
int seasonAnchorYear(DateTime now) => now.month == 1 ? now.year - 1 : now.year;

/// Quy đổi lựa chọn trên giao diện thành khoảng ngày cụ thể.
///
/// [customFrom]/[customTo] chỉ dùng khi [range] là [InvoiceTimeRange.custom].
/// [season] chỉ dùng khi [range] là [InvoiceTimeRange.season].
InvoiceDateRange resolveInvoiceDateRange({
  required InvoiceTimeRange range,
  DateTime? customFrom,
  DateTime? customTo,
  InvoiceSeason? season,
  DateTime? now,
}) {
  final today = _dayStart(now ?? DateTime.now());
  switch (range) {
    case InvoiceTimeRange.all:
      return InvoiceDateRange.all;
    case InvoiceTimeRange.today:
      return InvoiceDateRange(from: today, to: today, label: 'Hôm nay');
    case InvoiceTimeRange.week:
      // Tuần bắt đầu thứ hai theo cách người Việt đọc lịch.
      final monday = today.subtract(Duration(days: today.weekday - 1));
      return InvoiceDateRange(from: monday, to: today, label: 'Tuần này');
    case InvoiceTimeRange.month:
      return InvoiceDateRange(from: DateTime(today.year, today.month, 1), to: today, label: 'Tháng này');
    case InvoiceTimeRange.quarter:
      final firstMonth = ((today.month - 1) ~/ 3) * 3 + 1;
      return InvoiceDateRange(
        from: DateTime(today.year, firstMonth, 1),
        to: today,
        label: 'Quý ${((today.month - 1) ~/ 3) + 1}',
      );
    case InvoiceTimeRange.year:
      return InvoiceDateRange(from: DateTime(today.year, 1, 1), to: today, label: 'Năm nay');
    case InvoiceTimeRange.season:
      final selected = season ?? currentSeason(today);
      final bounds = seasonRange(selected, seasonAnchorYear(today));
      return InvoiceDateRange(from: bounds.from, to: bounds.to, label: selected.label);
    case InvoiceTimeRange.custom:
      if (customFrom == null && customTo == null) {
        return const InvoiceDateRange(label: 'Tùy chọn');
      }
      final from = customFrom == null ? null : _dayStart(customFrom);
      final to = customTo == null ? null : _dayStart(customTo);
      return InvoiceDateRange(from: from, to: to, label: 'Tùy chọn');
  }
}

/// Tiêu chí sắp xếp danh sách hóa đơn; giá trị khớp tham số `sort` của API.
enum InvoiceSort {
  newest('createdAt_desc', 'Mới nhất'),
  oldest('createdAt_asc', 'Cũ nhất'),
  codeAsc('code_asc', 'Mã A → Z'),
  codeDesc('code_desc', 'Mã Z → A'),
  amountDesc('amount_desc', 'Số tiền cao → thấp'),
  amountAsc('amount_asc', 'Số tiền thấp → cao');

  final String apiValue;
  final String label;

  const InvoiceSort(this.apiValue, this.label);
}
