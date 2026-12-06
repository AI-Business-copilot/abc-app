import '../../invoices/models/invoice_filters.dart';

/// Dùng lại bộ lọc thời gian đã được kiểm chứng ở màn Hóa đơn.
/// Các typedef giúp màn Phiếu nhập có tên gọi riêng mà không nhân bản logic
/// mùa (Đông vắt qua năm) hay quy đổi ngày Việt Nam.
typedef PurchaseTimeRange = InvoiceTimeRange;
typedef PurchaseSeason = InvoiceSeason;
typedef PurchaseDateRange = InvoiceDateRange;

extension PurchaseTimeRangeLabel on PurchaseTimeRange {
  String get label => switch (this) {
        PurchaseTimeRange.all => 'Tất cả',
        PurchaseTimeRange.today => 'Hôm nay',
        PurchaseTimeRange.week => 'Tuần',
        PurchaseTimeRange.month => 'Tháng',
        PurchaseTimeRange.quarter => 'Quý',
        PurchaseTimeRange.year => 'Năm',
        PurchaseTimeRange.season => 'Mùa',
        PurchaseTimeRange.custom => 'Tùy chọn',
      };
}

PurchaseDateRange resolvePurchaseDateRange({
  required PurchaseTimeRange range,
  DateTime? customFrom,
  DateTime? customTo,
  PurchaseSeason? season,
  DateTime? now,
}) {
  return resolveInvoiceDateRange(
    range: range,
    customFrom: customFrom,
    customTo: customTo,
    season: season,
    now: now,
  );
}

/// Backend /purchases/receipts chưa có tham số sort. Danh sách được nạp đủ
/// rồi sắp xếp trên máy; các giá trị này là khóa comparator.
enum PurchaseReceiptSort {
  newest('Mới nhất'),
  oldest('Cũ nhất'),
  codeAsc('Mã A → Z'),
  codeDesc('Mã Z → A'),
  amountDesc('Số tiền cao → thấp'),
  amountAsc('Số tiền thấp → cao');

  final String label;
  const PurchaseReceiptSort(this.label);
}
