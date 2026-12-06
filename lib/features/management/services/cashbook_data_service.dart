import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import 'package:abc_app/features/invoices/models/invoice_models.dart';
import '../models/cash_voucher.dart';
import '../models/cashbook_model.dart';
import '../models/report_models.dart';
import 'cashbook_service.dart';

/// Tập ca/quỹ đã tải và lọc theo kỳ, dùng chung cho sổ quỹ và báo cáo.
class CashbookSnapshot {
  final List<CashShiftItem> shifts;
  final List<CashTransactionItem> transactions;
  final int openingCents;
  final bool truncated;

  const CashbookSnapshot({
    this.shifts = const [],
    this.transactions = const [],
    this.openingCents = 0,
    this.truncated = false,
  });
}

/// Backend cash-shifts không có tham số từ/đến nên mobile tải rồi lọc ngày.
/// Giới hạn số trang để tránh kéo cả lịch sử khi dữ liệu lớn.
class CashbookDataService {
  final _service = CashbookService();

  Future<CashbookSnapshot> load({
    required InvoiceDateRange range,
    int maxShiftPages = 10,
    int maxShifts = 30,
    int maxTxPagesPerShift = 3,
  }) async {
    final shifts = <CashShiftItem>[];
    var page = 1;
    var truncated = false;
    while (page <= maxShiftPages && shifts.length < maxShifts) {
      final result = await _service.getSummary(page: page, pageSize: 50);
      for (final shift in result.shifts) {
        final opened = DateTime.tryParse(shift.openedAt);
        if (opened != null && !range.containsDate(opened)) continue;
        shifts.add(shift);
        if (shifts.length >= maxShifts) {
          truncated = true;
          break;
        }
      }
      if (page >= result.totalPages) break;
      page++;
    }
    shifts.sort((a, b) => a.openedAt.compareTo(b.openedAt));

    final transactions = <CashTransactionItem>[];
    for (final shift in shifts) {
      for (var txPage = 1; txPage <= maxTxPagesPerShift; txPage++) {
        // Backend /cash-shifts giới hạn pageSize tối đa 50; gửi 100 sẽ bị 400.
        final result = await _service.getTransactions(shift.id, page: txPage, pageSize: 50);
        for (final tx in result.items) {
          final created = DateTime.tryParse(tx.createdAt);
          if (created != null && !range.containsDate(created)) continue;
          transactions.add(tx);
        }
        if (!result.hasMore) break;
        if (txPage == maxTxPagesPerShift) truncated = true;
      }
    }
    transactions.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final opening = shifts.isEmpty
        ? 0
        : decimalMoneyToCents(shifts.first.openingCash);

    return CashbookSnapshot(
      shifts: shifts,
      transactions: transactions,
      openingCents: opening,
      truncated: truncated,
    );
  }

  String messageOf(Object error) => _service.messageOf(error);

  /// Chuyển phiếu thu/chi thành dòng báo cáo. Phương thức luôn là tiền mặt
  /// vì CashTransaction chỉ ghi nhận trong quỹ tiền mặt.
  List<DailyCashEntry> voucherEntries(List<CashTransactionItem> transactions) {
    return transactions.map((tx) {
      return DailyCashEntry(
        code: tx.voucherCode,
        direction: tx.transactionType,
        createdAt: tx.createdAt,
        category: tx.categoryLabel,
        counterparty: tx.displayCounterparty,
        paymentMethod: 'Tiền mặt',
        amountCents: decimalMoneyToCents(tx.amount),
        note: tx.displayNote,
        source: 'CASH_TXN',
      );
    }).toList();
  }

  /// Phiếu lưu tại /cashbook đã có đủ mã, ngày, danh mục và người nhận nên
  /// không cần giải mã ghi chú như phiếu trong ca tiền mặt cũ.
  List<DailyCashEntry> serverVoucherEntries(List<CashVoucherItem> vouchers) {
    return vouchers.map((voucher) {
      return DailyCashEntry(
        code: voucher.code,
        direction: voucher.direction,
        createdAt: voucher.createdAt,
        category: voucher.displayCategory,
        counterparty: voucher.displayCounterparty,
        paymentMethod: voucher.isBank ? 'Chuyển khoản' : 'Tiền mặt',
        amountCents: voucher.amountCents,
        note: voucher.notes,
        source: voucher.isBank ? 'BANK_VOUCHER' : 'CASH_VOUCHER',
      );
    }).toList();
  }

  /// Chuyển phiếu thu của hóa đơn thành dòng báo cáo; dùng cho tab ngân hàng
  /// và phần phương thức thanh toán của báo cáo cuối ngày.
  List<DailyCashEntry> orderPaymentEntries(
    List<InvoiceOrder> orders, {
    bool cashOnly = false,
  }) {
    final entries = <DailyCashEntry>[];
    for (final order in orders) {
      if (order.status == 'CANCELLED') continue;
      for (final payment in order.payments) {
        final isCash = payment.method.toUpperCase() == 'CASH';
        if (isCash != cashOnly) continue;
        entries.add(DailyCashEntry(
          code: order.code,
          direction: 'IN',
          createdAt: payment.createdAt.isEmpty ? order.createdAt : payment.createdAt,
          category: 'Bán hàng',
          counterparty: order.customerDisplayName,
          paymentMethod: PaymentMethodTotal(method: payment.method).label,
          amountCents: decimalMoneyToCents(payment.amount),
          note: payment.reference,
          source: 'ORDER_PAYMENT',
        ));
      }
    }
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }
}
