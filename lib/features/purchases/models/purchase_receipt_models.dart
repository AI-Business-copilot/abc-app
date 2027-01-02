import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/utils/money_format.dart';

/// Sinh mã phiếu nhập gợi ý: PN-yyyyMMdd-XXXX.
String generateReceiptCode([DateTime? now]) {
  final d = now ?? DateTime.now();
  final stamp =
      '${d.year.toString().padLeft(4, '0')}'
      '${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}';
  final suffix = DateTime.now().microsecondsSinceEpoch
      .remainder(0xFFFF)
      .toRadixString(16)
      .toUpperCase()
      .padLeft(4, '0');
  return 'PN-$stamp-$suffix';
}

/// Dòng hàng trong phiếu nhập (GET /purchases/receipts/:id).
/// Backend F03 chưa có cột VAT/giảm giá trên phiếu nên các trường đó
/// cố tình không có ở đây — không tự tính số liệu kế toán.
class PurchaseReceiptItem {
  final String id;
  final String poItemId;
  final String variantId;
  final String sku;
  final String productName;
  final String unitOfMeasure;
  final int receivedQty;
  final int orderedQty;
  final String actualCost;
  final String subtotal;
  final String lotNumber;
  final String manufacturingDate;
  final String expirationDate;
  final String? purchaseUnit, purchasePrice, purchaseGroup;
  final int? purchaseQty, unitsPerPurchase;

  const PurchaseReceiptItem({
    required this.id,
    required this.poItemId,
    required this.variantId,
    required this.sku,
    required this.productName,
    required this.unitOfMeasure,
    required this.receivedQty,
    required this.orderedQty,
    required this.actualCost,
    required this.subtotal,
    required this.lotNumber,
    required this.manufacturingDate,
    required this.expirationDate,
    this.purchaseUnit,
    this.purchasePrice,
    this.purchaseGroup,
    this.purchaseQty,
    this.unitsPerPurchase,
  });

  bool get packed => purchaseQty != null && purchaseUnit != null && unitsPerPurchase != null;
  String get receivingUnit => packed ? purchaseUnit! : unitOfMeasure;
  String get receivingPrice => packed ? purchasePrice ?? actualCost : actualCost;
  int get receivingQty => packed ? purchaseQty! : receivedQty;
  String get quantityDescription => packed
      ? '$purchaseQty $purchaseUnit × $unitsPerPurchase → $receivedQty $unitOfMeasure'
      : 'Nhận lẻ: $receivedQty $unitOfMeasure';

  factory PurchaseReceiptItem.fromJson(Map<String, dynamic> json) {
    final variant = json['variant'] is Map<String, dynamic>
        ? json['variant'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final template = variant['template'] is Map<String, dynamic>
        ? variant['template'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final lot = json['lot'] is Map<String, dynamic>
        ? json['lot'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final poItem = json['poItem'] is Map<String, dynamic>
        ? json['poItem'] as Map<String, dynamic>
        : const <String, dynamic>{};

    return PurchaseReceiptItem(
      id: json['id']?.toString() ?? '',
      poItemId: json['poItemId']?.toString() ?? '',
      variantId: json['variantId']?.toString() ?? '',
      sku: json['sku']?.toString() ?? variant['sku']?.toString() ?? '',
      productName: template['name']?.toString() ?? 'Hàng hóa',
      unitOfMeasure: template['unitOfMeasure']?.toString() ?? 'cái',
      receivedQty: (json['receivedQty'] as num?)?.toInt() ?? 0,
      orderedQty: (poItem['orderedQty'] as num?)?.toInt() ?? 0,
      actualCost: json['actualCost']?.toString() ?? '0.00',
      subtotal: json['subtotal']?.toString() ?? '0.00',
      lotNumber: lot['lotNumber']?.toString() ?? '',
      manufacturingDate: lot['manufacturingDate']?.toString() ?? '',
      expirationDate: lot['expirationDate']?.toString() ?? '',
      purchaseUnit: json['purchaseUnit']?.toString(),
      purchasePrice: json['purchasePrice']?.toString(),
      purchaseGroup: json['purchaseGroup']?.toString(),
      purchaseQty: (json['purchaseQty'] as num?)?.toInt(),
      unitsPerPurchase: (json['unitsPerPurchase'] as num?)?.toInt(),
    );
  }
}

/// Phiếu nhập hàng (PurchaseReceipt) — danh sách không trả dòng hàng,
/// chi tiết mới có [items].
class PurchaseReceipt {
  final String id;
  final String code;
  final String status;
  final String supplierId;
  final String supplierName;
  final String supplierPhone;
  final String contactPerson;
  final String poId;
  final String poCode;
  final String receivedAt;
  final String createdAt;
  final String totalAmount;
  final String paidAmount;
  final String debtAmount;
  final String? payableAmount;
  String get outstandingAmount => payableAmount ?? debtAmount;
  final String createdByName;
  final List<PurchaseReceiptItem> items;

  const PurchaseReceipt({
    required this.id,
    required this.code,
    required this.status,
    required this.supplierId,
    required this.supplierName,
    required this.supplierPhone,
    required this.contactPerson,
    required this.poId,
    required this.poCode,
    required this.receivedAt,
    required this.createdAt,
    required this.totalAmount,
    required this.paidAmount,
    required this.debtAmount,
    this.payableAmount,
    required this.createdByName,
    this.items = const [],
  });

  bool get hasItems => items.isNotEmpty;

  int get itemCount => items.length;

  int get totalQty => items.fold<int>(0, (sum, item) => sum + item.receivedQty);

  factory PurchaseReceipt.fromJson(Map<String, dynamic> json) {
    final supplier = json['supplier'] is Map<String, dynamic>
        ? json['supplier'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final po = json['po'] is Map<String, dynamic>
        ? json['po'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final creator = json['createdByUser'] is Map<String, dynamic>
        ? json['createdByUser'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawItems = json['purchaseReceiptItems'] is List
        ? json['purchaseReceiptItems'] as List
        : const [];

    return PurchaseReceipt(
      id: json['id']?.toString() ?? '',
      code: json['receiptCode']?.toString() ?? '',
      status: json['status']?.toString() ?? 'RECEIVED',
      supplierId: json['supplierId']?.toString() ?? '',
      supplierName: supplier['name']?.toString() ?? 'Nhà cung cấp',
      supplierPhone: supplier['phone']?.toString() ?? '',
      contactPerson: supplier['contactPerson']?.toString() ?? '',
      poId: json['poId']?.toString() ?? po['id']?.toString() ?? '',
      poCode: po['poCode']?.toString() ?? '',
      receivedAt: json['receivedAt']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      totalAmount: json['totalAmount']?.toString() ?? '0.00',
      paidAmount: json['paidAmount']?.toString() ?? '0.00',
      debtAmount: json['debtAmount']?.toString() ?? '0.00',
      payableAmount: json['payableAmount']?.toString(),
      createdByName: creator['fullName']?.toString() ?? '',
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map((e) => PurchaseReceiptItem.fromJson(e))
          .toList(),
    );
  }
}

/// Tổng hợp trên toàn bộ tập đã lọc (không chỉ trang hiện tại).
class PurchaseReceiptSummary {
  final int receiptCount;
  final int cancelledCount;
  final int totalQty;
  final String totalAmount;
  final String paidAmount;
  final String debtAmount;

  const PurchaseReceiptSummary({
    required this.receiptCount,
    required this.cancelledCount,
    required this.totalQty,
    required this.totalAmount,
    required this.paidAmount,
    required this.debtAmount,
  });

  static const empty = PurchaseReceiptSummary(
    receiptCount: 0,
    cancelledCount: 0,
    totalQty: 0,
    totalAmount: '0.00',
    paidAmount: '0.00',
    debtAmount: '0.00',
  );

  /// Phiếu RECEIVED được tính vào tổng tiền hàng; phiếu CANCELLED chỉ đếm số phiếu.
  factory PurchaseReceiptSummary.fromReceipts(List<PurchaseReceipt> receipts) {
    final active = receipts
        .where((r) => r.status.toUpperCase() != 'CANCELLED')
        .toList();
    return PurchaseReceiptSummary(
      receiptCount: receipts.length,
      cancelledCount: receipts.length - active.length,
      totalQty: active.fold<int>(0, (sum, r) => sum + r.totalQty),
      totalAmount: sumDecimalMoney(active.map((r) => r.totalAmount)),
      paidAmount: sumDecimalMoney(active.map((r) => r.paidAmount)),
      debtAmount: sumDecimalMoney(active.map((r) => r.debtAmount)),
    );
  }

  PurchaseReceiptSummary copyWithQty(int qty) => PurchaseReceiptSummary(
    receiptCount: receiptCount,
    cancelledCount: cancelledCount,
    totalQty: qty,
    totalAmount: totalAmount,
    paidAmount: paidAmount,
    debtAmount: debtAmount,
  );
}

String receiptStatusLabel(String status) {
  switch (status.toUpperCase()) {
    case 'RECEIVED':
      return 'Đã nhập';
    case 'CANCELLED':
      return 'Đã hủy';
    default:
      return status;
  }
}

Color receiptStatusColor(String status) {
  switch (status.toUpperCase()) {
    case 'RECEIVED':
      return const Color(0xFF047857);
    case 'CANCELLED':
      return const Color(0xFFC1121F);
    default:
      return const Color(0xFF64748B);
  }
}

class PurchaseReceiptPage {
  final List<PurchaseReceipt> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  const PurchaseReceiptPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  bool get hasMore => page < totalPages;

  factory PurchaseReceiptPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] is List ? json['items'] as List : const [];
    final pagination = json['pagination'] is Map<String, dynamic>
        ? json['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};

    return PurchaseReceiptPage(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map((e) => PurchaseReceipt.fromJson(e))
          .toList(),
      page: (pagination['page'] as num?)?.toInt() ?? 1,
      pageSize: (pagination['pageSize'] as num?)?.toInt() ?? 20,
      total: (pagination['total'] as num?)?.toInt() ?? 0,
      totalPages: (pagination['totalPages'] as num?)?.toInt() ?? 1,
    );
  }
}
