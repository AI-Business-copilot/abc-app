import 'package:intl/intl.dart';
import 'package:abc_app/core/utils/money_format.dart';

/// Dòng hàng trong hóa đơn (OrderItem từ GET /sales/orders).
/// Tiền trong API là chuỗi decimal, giữ nguyên dạng chuỗi để hiển thị.
class InvoiceItem {
  final String id;
  final String sku;
  final String productName;
  final String lotNumber;
  final double quantity;
  final String unitPrice;
  final String discountAmount;
  final String subtotal;

  InvoiceItem({
    required this.id,
    required this.sku,
    required this.productName,
    required this.lotNumber,
    required this.quantity,
    required this.unitPrice,
    required this.discountAmount,
    required this.subtotal,
  });

  factory InvoiceItem.fromJson(Map<String, dynamic> json) {
    final variant = json['variant'] is Map ? json['variant'] as Map<String, dynamic> : const {};
    final template = variant['template'] is Map ? variant['template'] as Map<String, dynamic> : const {};
    final lotItem = json['lotItem'] is Map ? json['lotItem'] as Map<String, dynamic> : const {};
    final lot = lotItem['lot'] is Map ? lotItem['lot'] as Map<String, dynamic> : const {};

    return InvoiceItem(
      id: json['id']?.toString() ?? '',
      sku: variant['sku']?.toString() ?? '',
      productName: template['name']?.toString() ?? 'Hàng hóa',
      lotNumber: lot['lotNumber']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
      unitPrice: json['unitPrice']?.toString() ?? '0',
      discountAmount: json['discountAmount']?.toString() ?? '0',
      subtotal: json['subtotal']?.toString() ?? '0',
    );
  }
}

/// Phiếu thu trong hóa đơn (OrderPayment từ GET /sales/orders).
class InvoicePayment {
  final String id;
  final String method;
  final String amount;
  final String reference;
  final String createdAt;

  InvoicePayment({
    required this.id,
    required this.method,
    required this.amount,
    required this.reference,
    required this.createdAt,
  });

  factory InvoicePayment.fromJson(Map<String, dynamic> json) {
    return InvoicePayment(
      id: json['id']?.toString() ?? '',
      method: json['paymentMethod']?.toString() ?? 'CASH',
      amount: json['amount']?.toString() ?? '0',
      reference: json['paymentReference']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
    );
  }
}

/// Một hóa đơn = một đơn hàng bán lẻ.
class InvoiceOrder {
  final String id;
  final String code;
  final String status;
  final String createdAt;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String cashierName;
  final String totalGrossAmount;
  final String discountAmount;
  final String totalNetAmount;
  final String grossProfit;
  final String cogsAmount;
  final List<InvoiceItem> items;
  final List<InvoicePayment> payments;

  InvoiceOrder({
    required this.id,
    required this.code,
    required this.status,
    required this.createdAt,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.cashierName,
    required this.totalGrossAmount,
    required this.discountAmount,
    required this.totalNetAmount,
    required this.grossProfit,
    this.cogsAmount = '',
    required this.items,
    required this.payments,
  });

  int get itemCount => items.length;

  /// Tổng số lượng hàng đã bán (cộng quantity của mọi dòng).
  int get totalQuantity => items.fold(0, (sum, item) => sum + item.quantity.round());

  /// Giá vốn lấy trực tiếp từ backend; đơn cũ chưa có trường thì suy từ lãi gộp.
  int get cogsCents => cogsAmount.trim().isEmpty
      ? decimalMoneyToCents(totalNetAmount) - decimalMoneyToCents(grossProfit)
      : decimalMoneyToCents(cogsAmount);

  /// Khách vãng lai: đơn không gắn hồ sơ khách hàng.
  bool get isWalkIn => customerId.isEmpty;

  /// Tên hiển thị: tên khách đã lưu, hoặc "Khách lẻ" cho khách vãng lai.
  String get customerDisplayName => customerName.isNotEmpty ? customerName : 'Khách lẻ';

  /// Khách đã trả = tổng các phiếu thu. Cộng bằng cents để không lệch số lẻ.
  String get paidAmount => sumDecimalMoney(payments.map((payment) => payment.amount));

  /// Còn phải thu = khách cần trả − khách đã trả.
  String get outstandingAmount =>
      centsToDecimalMoney(decimalMoneyToCents(totalNetAmount) - decimalMoneyToCents(paidAmount));

  bool get isFullyPaid => decimalMoneyToCents(outstandingAmount) <= 0;

  factory InvoiceOrder.fromJson(Map<String, dynamic> json) {
    final customer = json['customer'] is Map ? json['customer'] as Map<String, dynamic> : null;
    final cashier = json['cashier'] is Map ? json['cashier'] as Map<String, dynamic> : null;
    final rawItems = json['orderItems'] is List ? json['orderItems'] as List : const [];
    final rawPayments = json['orderPayments'] is List ? json['orderPayments'] as List : const [];

    return InvoiceOrder(
      id: json['id']?.toString() ?? '',
      code: json['orderCode']?.toString() ?? '',
      status: json['status']?.toString() ?? 'DRAFT',
      createdAt: json['createdAt']?.toString() ?? '',
      customerId: json['customerId']?.toString() ?? '',
      customerName: customer?['name']?.toString() ?? '',
      customerPhone: customer?['phone']?.toString() ?? '',
      cashierName: cashier?['fullName']?.toString() ?? cashier?['email']?.toString() ?? '',
      totalGrossAmount: json['totalGrossAmount']?.toString() ?? '0',
      discountAmount: json['discountAmount']?.toString() ?? '0',
      totalNetAmount: json['totalNetAmount']?.toString() ?? '0',
      grossProfit: json['grossProfit']?.toString() ?? '0',
      cogsAmount: json['totalCogsAmount']?.toString() ?? '',
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map((e) => InvoiceItem.fromJson(e))
          .toList(),
      payments: rawPayments
          .whereType<Map<String, dynamic>>()
          .map((e) => InvoicePayment.fromJson(e))
          .toList(),
    );
  }
}

/// Tổng hợp của toàn bộ tập hóa đơn khớp bộ lọc (không chỉ trang đang xem).
class InvoiceSummary {
  /// Số hóa đơn khớp bộ lọc, gồm cả đơn đã hủy.
  final int orderCount;

  /// Số hóa đơn được tính doanh thu (loại đơn đã hủy).
  final int revenueOrderCount;
  final String totalNetAmount;
  final String totalDiscountAmount;

  const InvoiceSummary({
    this.orderCount = 0,
    this.revenueOrderCount = 0,
    this.totalNetAmount = '0',
    this.totalDiscountAmount = '0',
  });

  static const empty = InvoiceSummary();

  bool get hasCancelled => orderCount > revenueOrderCount;

  factory InvoiceSummary.fromJson(Map<String, dynamic> json) {
    return InvoiceSummary(
      orderCount: (json['orderCount'] as num?)?.toInt() ?? 0,
      revenueOrderCount: (json['revenueOrderCount'] as num?)?.toInt() ?? 0,
      totalNetAmount: json['totalNetAmount']?.toString() ?? '0',
      totalDiscountAmount: json['totalDiscountAmount']?.toString() ?? '0',
    );
  }
}

/// Trang kết quả danh sách hóa đơn.
class InvoicePage {
  final List<InvoiceOrder> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;
  final InvoiceSummary summary;

  InvoicePage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
    this.summary = InvoiceSummary.empty,
  });

  bool get hasMore => page < totalPages;

  factory InvoicePage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] is List ? json['items'] as List : const [];
    final pagination = json['pagination'] is Map
        ? json['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final summary = json['summary'] is Map ? json['summary'] as Map<String, dynamic> : null;

    return InvoicePage(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map((e) => InvoiceOrder.fromJson(e))
          .toList(),
      page: (pagination['page'] as num?)?.toInt() ?? 1,
      pageSize: (pagination['pageSize'] as num?)?.toInt() ?? 20,
      total: (pagination['total'] as num?)?.toInt() ?? 0,
      totalPages: (pagination['totalPages'] as num?)?.toInt() ?? 1,
      summary: summary == null ? InvoiceSummary.empty : InvoiceSummary.fromJson(summary),
    );
  }
}

/// Giữ tên cũ để các màn hình hóa đơn không phải đổi imports.
String formatInvoiceMoney(Object? value) => formatDecimalMoney(value);

/// Số lượng hàng: bỏ phần ",0" thừa, ví dụ 3.0 -> "3", 1.5 -> "1,5".
String formatInvoiceQuantity(Object? value) {
  final number = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
  if (number == null) return '—';
  if (number == number.roundToDouble()) return number.round().toString();
  return number.toString().replaceAll('.', ',');
}

/// Ngày ISO từ API (UTC) hiển thị theo giờ địa phương.
String formatInvoiceDate(Object? value, {bool withTime = true}) {
  final raw = value?.toString() ?? '';
  if (raw.isEmpty) return '—';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  final local = parsed.toLocal();
  return withTime
      ? DateFormat('dd/MM/yyyy HH:mm').format(local)
      : DateFormat('dd/MM/yyyy').format(local);
}

String invoiceStatusLabel(String status) {
  switch (status.toUpperCase()) {
    case 'COMPLETED':
      return 'Hoàn tất';
    case 'CANCELLED':
      return 'Đã hủy';
    case 'DRAFT':
      return 'Nháp';
    default:
      return status;
  }
}

String invoicePaymentLabel(String method) {
  switch (method.toUpperCase()) {
    case 'CASH':
      return 'Tiền mặt';
    case 'BANK_TRANSFER':
      return 'Chuyển khoản';
    case 'VIETQR':
      return 'VietQR';
    case 'PROMOTION':
      return 'Khuyến mãi';
    default:
      return method;
  }
}
