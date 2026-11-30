import 'package:dio/dio.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import '../models/cash_voucher.dart';
import '../models/management_return.dart';
import '../models/report_models.dart';
import 'cashbook_api_service.dart';
import 'cashbook_data_service.dart';
import 'customer_insights_service.dart';
import 'management_returns_service.dart';

/// Tổng hợp dữ liệu thật từ hóa đơn, phiếu trả, ca tiền mặt và sổ quỹ.
/// Các con số backend đã lưu (giá vốn, phí trả, phiếu ngân hàng) được dùng
/// trực tiếp; mobile chỉ gộp theo kỳ chứ không tự bịa số.
class ReportsService {
  final _orders = CustomerInsightsService();
  final _returns = ManagementReturnsService();
  final _cash = CashbookDataService();
  final _vouchers = CashbookApiService();

  Future<DailyReportData> loadDaily(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day, 23, 59, 59);
    final range = InvoiceDateRange(from: start, to: end, label: 'Hôm nay');

    final orders = await _orders.loadOrders(range: range);
    final allReturns = await _returns.getAll();
    final returns = allReturns.where((item) {
      final created = DateTime.tryParse(item.createdAt);
      return item.isCompleted && created != null && range.containsDate(created);
    }).toList();
    final cash = await _cash.load(range: range);
    var vouchers = <CashVoucherItem>[];
    try {
      vouchers = await _vouchers.loadVouchers(range: range);
    } catch (_) {
      // Giữ báo cáo chạy được khi cụm sổ quỹ cũ chưa có endpoint /cashbook.
    }

    final activeOrders = orders.where((o) => o.status != 'CANCELLED').toList();
    final products = aggregateSoldProducts(activeOrders);
    final paymentTotals = aggregatePaymentMethods(activeOrders);

    final cashVouchers = vouchers.where((voucher) => !voucher.isBank).toList();
    final cashIn = cash.transactions
            .where((tx) => tx.transactionType == 'IN')
            .fold<int>(0, (sum, tx) => sum + decimalMoneyToCents(tx.amount)) +
        cashVouchers.where((v) => v.isIn).fold<int>(0, (sum, v) => sum + v.amountCents);
    final cashOut = cash.transactions
            .where((tx) => tx.transactionType == 'OUT')
            .fold<int>(0, (sum, tx) => sum + decimalMoneyToCents(tx.amount)) +
        cashVouchers.where((v) => !v.isIn).fold<int>(0, (sum, v) => sum + v.amountCents);
    final returnFee = returns.fold<int>(0, (sum, item) => sum + item.feeCents);

    final entries = <DailyCashEntry>[
      ..._cash.voucherEntries(cash.transactions),
      ..._cash.serverVoucherEntries(vouchers),
      ..._cash.orderPaymentEntries(activeOrders, cashOnly: true),
      ..._cash.orderPaymentEntries(activeOrders, cashOnly: false),
      ..._returnEntries(returns),
    ];
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    int methodCents(String method) => paymentTotals
        .where((e) => e.method.toUpperCase() == method)
        .fold<int>(0, (sum, e) => sum + e.amountCents);

    return DailyReportData(
      day: start,
      orderCount: activeOrders.length,
      revenueCents: activeOrders.fold<int>(
          0, (sum, o) => sum + decimalMoneyToCents(o.totalNetAmount)),
      discountCents: activeOrders.fold<int>(
          0, (sum, o) => sum + decimalMoneyToCents(o.discountAmount)),
      productQty: products.fold<int>(0, (sum, p) => sum + p.qty),
      products: products,
      otherIncomeCents: cashIn,
      returnCount: returns.length,
      returnedQty: returns.fold<int>(0, (sum, r) => sum + r.totalQty),
      refundCents: returns.fold<int>(
          0, (sum, r) => sum + decimalMoneyToCents(r.totalRefundAmount)),
      returnFeeCents: returnFee,
      hasReturnFeeData: returns.isNotEmpty,
      cashInCents: cashIn,
      cashOutCents: cashOut,
      openingCents: cash.openingCents,
      cashPaymentCents: methodCents('CASH'),
      vietqrPaymentCents: methodCents('VIETQR'),
      bankTransferPaymentCents: methodCents('BANK_TRANSFER'),
      entries: entries,
    );
  }

  Future<SalesReportData> loadSales(InvoiceDateRange range) async {
    final orders = await _orders.loadOrders(range: range);
    final active = orders.where((o) => o.status != 'CANCELLED').toList();

    final byDay = <DateTime, SalesPoint>{};
    for (final order in active) {
      final created = DateTime.tryParse(order.createdAt);
      if (created == null) continue;
      final day = DateTime(created.year, created.month, created.day);
      final point = byDay[day] ?? SalesPoint(date: day);
      final revenue = decimalMoneyToCents(order.totalNetAmount);
      final cogs = order.cogsCents;
      final profit = decimalMoneyToCents(order.grossProfit);
      byDay[day] = SalesPoint(
        date: day,
        revenueCents: point.revenueCents + revenue,
        cogsCents: point.cogsCents + cogs,
        profitCents: point.profitCents + profit,
      );
    }

    final days = _daysToShow(range, byDay.keys.toList());
    final points = days.map((day) {
      final point = byDay[day];
      return point ?? SalesPoint(date: day);
    }).toList();

    final employees = <String, TopEmployee>{};
    for (final order in active) {
      final name = order.cashierName.isEmpty ? 'Không rõ' : order.cashierName;
      final current = employees[name] ?? TopEmployee(name: name, revenueCents: 0, orderCount: 0);
      employees[name] = TopEmployee(
        name: name,
        revenueCents: current.revenueCents + decimalMoneyToCents(order.totalNetAmount),
        orderCount: current.orderCount + 1,
      );
    }
    final topEmployees = employees.values.toList()
      ..sort((a, b) => b.revenueCents.compareTo(a.revenueCents));

    final products = aggregateSoldProducts(active);
    final revenue = active.fold<int>(
        0, (sum, o) => sum + decimalMoneyToCents(o.totalNetAmount));
    final profit = active.fold<int>(
        0, (sum, o) => sum + decimalMoneyToCents(o.grossProfit));
    final cogs = active.fold<int>(0, (sum, o) => sum + o.cogsCents);

    return SalesReportData(
      points: points,
      topEmployees: topEmployees.take(5).toList(),
      revenueCents: revenue,
      cogsCents: cogs,
      profitCents: profit,
      orderCount: active.length,
      productQty: products.fold<int>(0, (sum, p) => sum + p.qty),
      products: products.take(5).toList(),
    );
  }

  List<DateTime> _daysToShow(InvoiceDateRange range, List<DateTime> available) {
    if (available.isEmpty) return const [];
    available.sort();
    var start = range.from ?? available.first;
    var end = range.to ?? available.last;
    start = DateTime(start.year, start.month, start.day);
    end = DateTime(end.year, end.month, end.day);
    final lastAllowed = DateTime(end.year, end.month, end.day);
    if (range.from == null) {
      final capped = lastAllowed.subtract(const Duration(days: 89));
      if (start.isBefore(capped)) start = capped;
    }
    final days = <DateTime>[];
    var cursor = start;
    while (!cursor.isAfter(end) && days.length < 120) {
      days.add(cursor);
      cursor = cursor.add(const Duration(days: 1));
    }
    return days;
  }

  List<DailyCashEntry> _returnEntries(List<ManagementReturn> returns) {
    return returns.map((item) {
      return DailyCashEntry(
        code: item.code,
        direction: 'OUT',
        createdAt: item.createdAt,
        category: 'Hoàn tiền khách',
        counterparty: item.customerName.isNotEmpty ? item.customerName : 'Khách lẻ',
        paymentMethod: PaymentMethodTotal(method: item.refundMethod).label,
        amountCents: decimalMoneyToCents(item.totalRefundAmount),
        note: 'Đơn gốc ${item.originalOrderCode}',
        source: 'RETURN',
      );
    }).toList();
  }

  String messageOf(Object error) {
    if (error is DioException && error.response?.data is Map<String, dynamic>) {
      final message = (error.response!.data as Map<String, dynamic>)['error']?.toString();
      if (message != null && message.isNotEmpty) return message;
    }
    return 'Không tải được báo cáo. Kiểm tra kết nối máy chủ.';
  }
}
