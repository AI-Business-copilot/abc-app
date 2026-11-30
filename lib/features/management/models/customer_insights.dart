import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/invoices/models/invoice_models.dart';
import 'management_return.dart';

/// Tiêu chí sắp xếp danh sách khách hàng. Khác với API /sales/customers
/// (chỉ orderBy id desc), các tiêu chí này được áp dụng trên tập đã tải.
enum CustomerSort {
  newest('Mới nhất'),
  oldest('Cũ nhất'),
  nameAsc('Tên A → Z'),
  nameDesc('Tên Z → A'),
  spentDesc('Chi tiêu cao → thấp'),
  spentAsc('Chi tiêu thấp → cao');

  final String label;
  const CustomerSort(this.label);
}

/// Doanh thu và số đơn của một khách hàng trong kỳ đang lọc.
class CustomerSpend {
  final String customerId;
  final int amountCents;
  final int orderCount;

  const CustomerSpend({
    required this.customerId,
    this.amountCents = 0,
    this.orderCount = 0,
  });
}

/// Gộp doanh thu hóa đơn theo khách hàng. Đơn hủy vẫn nằm trong lịch sử
/// nhưng không tính vào "tổng tiền bán được".
Map<String, CustomerSpend> aggregateCustomerSpend(List<InvoiceOrder> orders) {
  final result = <String, CustomerSpend>{};
  for (final order in orders) {
    if (order.customerId.isEmpty || order.status == 'CANCELLED') continue;
    final current = result[order.customerId] ?? CustomerSpend(customerId: order.customerId);
    result[order.customerId] = CustomerSpend(
      customerId: order.customerId,
      amountCents: current.amountCents + decimalMoneyToCents(order.totalNetAmount),
      orderCount: current.orderCount + 1,
    );
  }
  return result;
}

/// Một dòng lịch sử giao dịch của khách hàng: bán hàng hoặc trả hàng.
class CustomerTransaction {
  final String id;
  final String code;
  final String type;
  final String createdAt;
  final String status;
  final int amountCents;
  final String performer;
  final String detailOrderId;

  const CustomerTransaction({
    required this.id,
    required this.code,
    required this.type,
    required this.createdAt,
    required this.status,
    required this.amountCents,
    required this.performer,
    required this.detailOrderId,
  });

  bool get isSale => type == 'SALE';

  String get statusLabel {
    if (isSale) {
      return switch (status) {
        'COMPLETED' => 'Hoàn tất',
        'DRAFT' => 'Nháp',
        'CANCELLED' => 'Đã hủy',
        _ => status,
      };
    }
    return switch (status) {
      'COMPLETED' => 'Hoàn tất',
      'CANCELLED' => 'Đã hủy',
      'DRAFT' => 'Nháp',
      _ => status,
    };
  }

  factory CustomerTransaction.fromOrder(InvoiceOrder order) => CustomerTransaction(
        id: order.id,
        code: order.code,
        type: 'SALE',
        createdAt: order.createdAt,
        status: order.status,
        amountCents: decimalMoneyToCents(order.totalNetAmount),
        performer: order.cashierName,
        detailOrderId: order.id,
      );

  factory CustomerTransaction.fromReturn(ManagementReturn item) => CustomerTransaction(
        id: item.id,
        code: item.code,
        type: 'RETURN',
        createdAt: item.createdAt,
        status: item.status,
        amountCents: decimalMoneyToCents(item.totalRefundAmount),
        performer: item.cashierName,
        // Phiếu trả luôn mở chi tiết hóa đơn gốc theo yêu cầu nghiệp vụ.
        detailOrderId: item.originalOrderId,
      );
}

/// Một khoản còn phải thu của khách hàng, lấy từ phần chưa thanh toán
/// của hóa đơn (tổng đơn − tổng phiếu thu).
class CustomerDebt {
  final String id;
  final String code;
  final String createdAt;
  final int paidCents;
  final int remainingCents;

  const CustomerDebt({
    required this.id,
    required this.code,
    required this.createdAt,
    required this.paidCents,
    required this.remainingCents,
  });

  factory CustomerDebt.fromJson(Map<String, dynamic> json) => CustomerDebt(
        id: json['id']?.toString() ?? '',
        code: json['code']?.toString() ?? '',
        createdAt: json['createdAt']?.toString() ?? '',
        paidCents: decimalMoneyToCents(json['paidAmount']?.toString() ?? '0'),
        remainingCents: decimalMoneyToCents(json['remainingAmount']?.toString() ?? '0'),
      );
}

List<CustomerDebt> aggregateCustomerDebts(List<InvoiceOrder> orders, String customerId) {
  final debts = <CustomerDebt>[];
  for (final order in orders) {
    if (order.customerId != customerId || order.status == 'CANCELLED') continue;
    final remaining = decimalMoneyToCents(order.outstandingAmount);
    if (remaining <= 0) continue;
    debts.add(CustomerDebt(
      id: order.id,
      code: order.code,
      createdAt: order.createdAt,
      paidCents: decimalMoneyToCents(order.paidAmount),
      remainingCents: remaining,
    ));
  }
  debts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return debts;
}

/// Tổng hợp nhanh cho màn hình chi tiết khách hàng.
class CustomerHistorySummary {
  final int saleCents;
  final int returnCents;
  final int transactionCount;

  const CustomerHistorySummary({
    this.saleCents = 0,
    this.returnCents = 0,
    this.transactionCount = 0,
  });

  factory CustomerHistorySummary.fromTransactions(List<CustomerTransaction> items) {
    var sale = 0;
    var returned = 0;
    for (final item in items) {
      if (item.isSale) {
        sale += item.amountCents;
      } else {
        returned += item.amountCents;
      }
    }
    return CustomerHistorySummary(
      saleCents: sale,
      returnCents: returned,
      transactionCount: items.length,
    );
  }
}
