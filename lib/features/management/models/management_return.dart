import 'package:abc_app/core/utils/money_format.dart';

/// Phiếu trả hàng dùng trong các màn hình quản lý/báo cáo.
/// Chỉ giữ các trường cần thiết từ GET /customer-returns để không phụ thuộc
/// vào toàn bộ payload của module F05.
class ManagementReturnItem {
  final String id;
  final String variantId;
  final String sku;
  final String productName;
  final int returnQty;
  final String refundAmount;
  final String condition;
  final String reason;

  const ManagementReturnItem({
    required this.id,
    required this.variantId,
    required this.sku,
    required this.productName,
    required this.returnQty,
    required this.refundAmount,
    required this.condition,
    required this.reason,
  });

  factory ManagementReturnItem.fromJson(Map<String, dynamic> json) {
    final variant = json['variant'] is Map<String, dynamic>
        ? json['variant'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return ManagementReturnItem(
      id: json['id']?.toString() ?? '',
      variantId: json['variantId']?.toString() ?? '',
      sku: variant['sku']?.toString() ?? '',
      productName: variant['name']?.toString() ??
          variant['templateName']?.toString() ??
          'Sản phẩm',
      returnQty: (json['returnQty'] as num?)?.toInt() ?? 0,
      refundAmount: json['refundAmount']?.toString() ?? '0.00',
      condition: json['itemCondition']?.toString() ?? '',
      reason: json['returnReason']?.toString() ?? '',
    );
  }
}

class ManagementReturn {
  final String id;
  final String code;
  final String createdAt;
  final String status;
  final String totalRefundAmount;
  final String feeAmount;
  final String refundMethod;
  final String cashierName;
  final String originalOrderId;
  final String originalOrderCode;
  final String customerId;
  final String customerName;
  final List<ManagementReturnItem> items;

  const ManagementReturn({
    required this.id,
    required this.code,
    required this.createdAt,
    required this.status,
    required this.totalRefundAmount,
    this.feeAmount = '0.00',
    required this.refundMethod,
    required this.cashierName,
    required this.originalOrderId,
    required this.originalOrderCode,
    required this.customerId,
    required this.customerName,
    required this.items,
  });

  bool get isCompleted => status == 'COMPLETED';

  int get totalQty => items.fold(0, (sum, item) => sum + item.returnQty);

  int get feeCents => decimalMoneyToCents(feeAmount);

  factory ManagementReturn.fromJson(Map<String, dynamic> json) {
    final original = json['originalOrder'] is Map<String, dynamic>
        ? json['originalOrder'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final customer = original['customer'] is Map<String, dynamic>
        ? original['customer'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final cashier = json['cashier'] is Map<String, dynamic>
        ? json['cashier'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawItems = json['customerReturnItems'] is List
        ? json['customerReturnItems'] as List
        : const [];

    return ManagementReturn(
      id: json['id']?.toString() ?? '',
      code: json['returnCode']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      totalRefundAmount: json['totalRefundAmount']?.toString() ?? '0.00',
      feeAmount: json['feeAmount']?.toString() ?? '0.00',
      refundMethod: json['refundMethod']?.toString() ?? '',
      cashierName: cashier['fullName']?.toString() ?? cashier['email']?.toString() ?? '',
      originalOrderId: original['id']?.toString() ?? '',
      originalOrderCode: original['orderCode']?.toString() ?? '',
      customerId: customer['id']?.toString() ?? '',
      customerName: customer['name']?.toString() ?? '',
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(ManagementReturnItem.fromJson)
          .toList(),
    );
  }
}
