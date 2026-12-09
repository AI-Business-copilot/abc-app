import 'package:flutter_test/flutter_test.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import 'package:abc_app/features/invoices/models/invoice_models.dart';

void main() {
  group('Tra cứu hóa đơn - bộ lọc thời gian', () {
    final now = DateTime(2026, 11, 28, 9, 30);

    test('Hôm nay lấy đúng một ngày theo lịch địa phương', () {
      final range = resolveInvoiceDateRange(
        range: InvoiceTimeRange.today,
        now: now,
      );

      expect(range.fromParam, '2026-11-28');
      expect(range.toParam, '2026-11-28');
      expect(range.label, 'Hôm nay');
    });

    test('Tuần bắt đầu từ thứ hai, tháng và quý chốt tại ngày hiện tại', () {
      final week = resolveInvoiceDateRange(range: InvoiceTimeRange.week, now: now);
      final month = resolveInvoiceDateRange(range: InvoiceTimeRange.month, now: now);
      final quarter = resolveInvoiceDateRange(range: InvoiceTimeRange.quarter, now: now);
      final year = resolveInvoiceDateRange(range: InvoiceTimeRange.year, now: now);

      expect(week.fromParam, '2026-11-23');
      expect(week.toParam, '2026-11-28');
      expect(month.fromParam, '2026-11-01');
      expect(quarter.fromParam, '2026-10-01');
      expect(quarter.label, 'Quý 4');
      expect(year.fromParam, '2026-01-01');
      expect(year.toParam, '2026-11-28');
    });

    test('Mùa đông tháng 1 nằm trong năm mùa trước', () {
      final january = DateTime(2026, 1, 15);
      final range = resolveInvoiceDateRange(
        range: InvoiceTimeRange.season,
        now: january,
      );

      expect(currentSeason(january), InvoiceSeason.winter);
      expect(seasonAnchorYear(january), 2025);
      expect(range.fromParam, '2025-11-01');
      expect(range.toParam, '2026-01-31');
      expect(range.label, 'Mùa Đông');
    });

    test('Mùa được chọn dùng năm của mùa đang mở', () {
      final range = resolveInvoiceDateRange(
        range: InvoiceTimeRange.season,
        season: InvoiceSeason.spring,
        now: now,
      );

      expect(range.fromParam, '2026-02-01');
      expect(range.toParam, '2026-04-30');
    });

    test('Tùy chọn gửi đúng khoảng từ người dùng', () {
      final range = resolveInvoiceDateRange(
        range: InvoiceTimeRange.custom,
        customFrom: DateTime(2026, 11, 1),
        customTo: DateTime(2026, 11, 12, 23, 59),
        now: now,
      );

      expect(range.fromParam, '2026-11-01');
      expect(range.toParam, '2026-11-12');
      expect(range.rangeText, '01/11/2026 – 12/11/2026');
    });

    test('Thứ tự sắp xếp khớp tham số API', () {
      expect(InvoiceSort.newest.apiValue, 'createdAt_desc');
      expect(InvoiceSort.oldest.apiValue, 'createdAt_asc');
      expect(InvoiceSort.codeAsc.apiValue, 'code_asc');
      expect(InvoiceSort.amountDesc.apiValue, 'amount_desc');
    });
  });

  group('Tra cứu hóa đơn - tổng hợp và công nợ', () {
    test('Summary đọc số hóa đơn, số đơn tính doanh thu và tiền từ API', () {
      final page = InvoicePage.fromJson({
        'items': [],
        'pagination': {'page': 1, 'pageSize': 20, 'total': 5, 'totalPages': 1},
        'summary': {
          'orderCount': 5,
          'revenueOrderCount': 4,
          'totalNetAmount': '1234567.89',
          'totalDiscountAmount': '100.00',
        },
      });

      expect(page.summary.orderCount, 5);
      expect(page.summary.revenueOrderCount, 4);
      expect(page.summary.totalNetAmount, '1234567.89');
      expect(page.summary.hasCancelled, isTrue);
      expect(formatInvoiceMoney(page.summary.totalNetAmount), '1.234.567,89 đ');
    });

    test('Tiền đã trả và còn phải thu cộng theo cents, không lệch số lẻ', () {
      final order = InvoiceOrder.fromJson({
        'orderCode': 'DH-001',
        'totalNetAmount': '1000.10',
        'orderPayments': [
          {'amount': '600.05'},
          {'amount': '200.00'},
        ],
      });

      expect(order.paidAmount, '800.05');
      expect(order.outstandingAmount, '200.05');
      expect(order.isFullyPaid, isFalse);
      expect(order.customerDisplayName, 'Khách lẻ');
      expect(order.isWalkIn, isTrue);
    });
  });
}
