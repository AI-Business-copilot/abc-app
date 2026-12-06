import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/invoices/models/invoice_models.dart';
import 'management_return.dart';

/// Sản phẩm với số lượng bán/trả được gộp theo SKU.
class ProductQty {
  final String name;
  final String sku;
  final int qty;
  final int amountCents;

  const ProductQty({
    required this.name,
    required this.sku,
    required this.qty,
    required this.amountCents,
  });
}

/// Doanh thu theo phương thức thanh toán; `method` là mã backend
/// (CASH, VIETQR, BANK_TRANSFER, EXCHANGE_OFFSET, NONE).
class PaymentMethodTotal {
  final String method;
  final int amountCents;
  final int count;

  const PaymentMethodTotal({
    required this.method,
    this.amountCents = 0,
    this.count = 0,
  });

  String get label => switch (method) {
        'CASH' => 'Tiền mặt',
        'VIETQR' => 'VietQR',
        'BANK_TRANSFER' => 'Chuyển khoản',
        'EXCHANGE_OFFSET' => 'Trừ vào đổi hàng',
        'NONE' => 'Không hoàn tiền',
        _ => method.isEmpty ? 'Khác' : method,
      };
}

/// Một dòng thu/chi trong báo cáo cuối ngày.
class DailyCashEntry {
  final String code;
  final String direction;
  final String createdAt;
  final String category;
  final String counterparty;
  final String paymentMethod;
  final int amountCents;
  final String note;
  final String source;

  const DailyCashEntry({
    required this.code,
    required this.direction,
    required this.createdAt,
    required this.category,
    required this.counterparty,
    required this.paymentMethod,
    required this.amountCents,
    required this.note,
    required this.source,
  });

  bool get isIn => direction == 'IN';
}

/// Toàn bộ số liệu báo cáo cuối ngày của một ngày cụ thể.
class DailyReportData {
  final DateTime day;
  final int orderCount;
  final int revenueCents;
  final int discountCents;
  final int productQty;
  final List<ProductQty> products;
  final int otherIncomeCents;
  final int returnCount;
  final int returnedQty;
  final int refundCents;
  final int returnFeeCents;
  final bool hasReturnFeeData;
  final int cashInCents;
  final int cashOutCents;
  final int openingCents;
  final int cashPaymentCents;
  final int vietqrPaymentCents;
  final int bankTransferPaymentCents;
  final List<DailyCashEntry> entries;

  const DailyReportData({
    required this.day,
    this.orderCount = 0,
    this.revenueCents = 0,
    this.discountCents = 0,
    this.productQty = 0,
    this.products = const [],
    this.otherIncomeCents = 0,
    this.returnCount = 0,
    this.returnedQty = 0,
    this.refundCents = 0,
    this.returnFeeCents = 0,
    this.hasReturnFeeData = false,
    this.cashInCents = 0,
    this.cashOutCents = 0,
    this.openingCents = 0,
    this.cashPaymentCents = 0,
    this.vietqrPaymentCents = 0,
    this.bankTransferPaymentCents = 0,
    this.entries = const [],
  });

  /// Chỉ hiện số khi backend đã trả về trường phí trả hàng.
  bool get hasReturnFee => hasReturnFeeData;
}

/// Một điểm trên biểu đồ đường báo cáo bán hàng.
class SalesPoint {
  final DateTime date;
  final int revenueCents;
  final int cogsCents;
  final int profitCents;

  const SalesPoint({
    required this.date,
    this.revenueCents = 0,
    this.cogsCents = 0,
    this.profitCents = 0,
  });
}

class TopEmployee {
  final String name;
  final int revenueCents;
  final int orderCount;

  const TopEmployee({
    required this.name,
    required this.revenueCents,
    required this.orderCount,
  });
}

class SalesReportData {
  final List<SalesPoint> points;
  final List<TopEmployee> topEmployees;
  final int revenueCents;
  final int cogsCents;
  final int profitCents;
  final int orderCount;
  final int productQty;
  final List<ProductQty> products;

  const SalesReportData({
    this.points = const [],
    this.topEmployees = const [],
    this.revenueCents = 0,
    this.cogsCents = 0,
    this.profitCents = 0,
    this.orderCount = 0,
    this.productQty = 0,
    this.products = const [],
  });
}

/// Gộp số lượng hàng bán theo tên/SKU để đáp ứng mục "sp nào" trong báo cáo.
List<ProductQty> aggregateSoldProducts(List<InvoiceOrder> orders) {
  final byKey = <String, ProductQty>{};
  for (final order in orders) {
    if (order.status == 'CANCELLED') continue;
    for (final item in order.items) {
      final key = item.sku.isNotEmpty ? item.sku : item.productName;
      final current = byKey[key] ?? ProductQty(name: item.productName, sku: item.sku, qty: 0, amountCents: 0);
      byKey[key] = ProductQty(
        name: current.name.isEmpty ? item.productName : current.name,
        sku: current.sku.isEmpty ? item.sku : current.sku,
        qty: current.qty + item.quantity.round(),
        amountCents: current.amountCents + decimalMoneyToCents(item.subtotal),
      );
    }
  }
  final result = byKey.values.toList()
    ..sort((a, b) => b.qty.compareTo(a.qty));
  return result;
}

/// Gộp số lượng hàng trả theo SKU.
List<ProductQty> aggregateReturnedProducts(List<ManagementReturn> returns) {
  final byKey = <String, ProductQty>{};
  for (final item in returns) {
    if (!item.isCompleted) continue;
    for (final line in item.items) {
      final key = line.sku.isNotEmpty ? line.sku : line.productName;
      final current = byKey[key] ?? ProductQty(name: line.productName, sku: line.sku, qty: 0, amountCents: 0);
      byKey[key] = ProductQty(
        name: current.name.isEmpty ? line.productName : current.name,
        sku: current.sku.isEmpty ? line.sku : current.sku,
        qty: current.qty + line.returnQty,
        amountCents: current.amountCents + decimalMoneyToCents(line.refundAmount),
      );
    }
  }
  return byKey.values.toList()..sort((a, b) => b.qty.compareTo(a.qty));
}

/// Tổng tiền theo phương thức thu từ hóa đơn.
List<PaymentMethodTotal> aggregatePaymentMethods(List<InvoiceOrder> orders) {
  final byMethod = <String, PaymentMethodTotal>{};
  for (final order in orders) {
    if (order.status == 'CANCELLED') continue;
    for (final payment in order.payments) {
      final method = payment.method.isEmpty ? 'OTHER' : payment.method;
      final current = byMethod[method] ?? PaymentMethodTotal(method: method, amountCents: 0, count: 0);
      byMethod[method] = PaymentMethodTotal(
        method: method,
        amountCents: current.amountCents + decimalMoneyToCents(payment.amount),
        count: current.count + 1,
      );
    }
  }
  return byMethod.values.toList()..sort((a, b) => b.amountCents.compareTo(a.amountCents));
}
