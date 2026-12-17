import 'package:abc_app/features/lots/models/lot_handling.dart';

/// One supplier the return slip can go to.
class VendorReturnSupplier {
  const VendorReturnSupplier({required this.id, required this.name, required this.phone});

  final String id;
  final String name;
  final String phone;

  factory VendorReturnSupplier.fromJson(Map<String, dynamic> json) => VendorReturnSupplier(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Nhà cung cấp',
        phone: json['phone']?.toString() ?? '',
      );
}

/// What the server knows about a lot before a return slip is written: where it came from, what is
/// on hand and what the supplier's near-expiry terms say.
class VendorReturnLotSource {
  const VendorReturnLotSource({
    required this.lotItemId,
    required this.lotNumber,
    required this.variantId,
    required this.sku,
    required this.productName,
    required this.quantityOnHand,
    required this.unitCost,
    this.expirationDate,
    this.supplierId,
    this.supplierName,
    this.supplierFrom,
    this.receiptId,
    this.receiptCode,
    this.receiptUnitCost,
    required this.returnInfo,
    required this.quarantined,
    required this.stock,
    required this.defective,
    required this.returnedQuantity,
  });

  final String lotItemId;
  final String lotNumber;
  final String variantId;
  final String sku;
  final String productName;
  final String? expirationDate;
  final int quantityOnHand;
  final double unitCost;

  /// The supplier of the lot's latest received receipt, else the SKU's catalog supplier.
  final String? supplierId;
  final String? supplierName;

  /// RECEIPT, CATALOG or null.
  final String? supplierFrom;

  final String? receiptId;
  final String? receiptCode;
  final double? receiptUnitCost;
  final LotReturnInfo returnInfo;
  final int quarantined;
  final int stock;
  final int defective;
  final int returnedQuantity;

  factory VendorReturnLotSource.fromJson(Map<String, dynamic> json) {
    final supplier = lotMap(json['supplier']);
    final receipt = lotMap(json['receipt']);
    final quarantine = lotMap(json['quarantine']);
    final returned = lotMap(json['returned']);
    return VendorReturnLotSource(
      lotItemId: json['lotItemId']?.toString() ?? '',
      lotNumber: json['lotNumber']?.toString() ?? '',
      variantId: json['variantId']?.toString() ?? '',
      sku: json['sku']?.toString() ?? '',
      productName: json['productName']?.toString() ?? '',
      expirationDate: json['expirationDate']?.toString(),
      quantityOnHand: lotInt(json['quantityOnHand']),
      unitCost: (json['unitCost'] as num?)?.toDouble() ?? 0,
      supplierId: supplier['id']?.toString(),
      supplierName: supplier['name']?.toString(),
      supplierFrom: json['supplierFrom']?.toString(),
      receiptId: receipt['id']?.toString(),
      receiptCode: receipt['code']?.toString(),
      receiptUnitCost: (receipt['unitCost'] as num?)?.toDouble(),
      returnInfo: LotReturnInfo.fromJson(lotMap(json['returnInfo'])),
      quarantined: lotInt(quarantine['quantity']),
      stock: lotInt(quarantine['stock']),
      defective: lotInt(quarantine['defective']),
      returnedQuantity: lotInt(returned['quantity']),
    );
  }
}

/// One line of a return slip, as the server answers it back.
class VendorReturnLine {
  const VendorReturnLine({
    required this.variantName,
    required this.sku,
    required this.lotNumber,
    required this.returnQty,
    required this.returnUnitPrice,
  });

  final String variantName;
  final String sku;
  final String? lotNumber;
  final int returnQty;
  final double? returnUnitPrice;

  factory VendorReturnLine.fromJson(Map<String, dynamic> json) {
    final variant = lotMap(json['variant']);
    final lotItem = lotMap(json['lotItem']);
    final lot = lotMap(lotItem['lot']);
    return VendorReturnLine(
      variantName: variant['name']?.toString() ?? 'Sản phẩm',
      sku: variant['sku']?.toString() ?? '',
      lotNumber: lot['lotNumber']?.toString(),
      returnQty: lotInt(json['returnQty']),
      returnUnitPrice: (json['returnUnitPrice'] as num?)?.toDouble(),
    );
  }
}

/// A written return slip.
class VendorReturnRecord {
  const VendorReturnRecord({
    required this.id,
    required this.returnCode,
    required this.supplierName,
    required this.createdAt,
    required this.createdByName,
    this.totalReturnValue,
    this.receiptCode,
    this.items = const [],
  });

  final String id;
  final String returnCode;
  final String supplierName;
  final DateTime? createdAt;
  final String createdByName;

  /// Hidden from staff, who do not read finance data.
  final double? totalReturnValue;
  final String? receiptCode;
  final List<VendorReturnLine> items;

  factory VendorReturnRecord.fromJson(Map<String, dynamic> json) {
    final supplier = lotMap(json['supplier']);
    final receipt = lotMap(json['receipt']);
    final createdBy = lotMap(json['createdByUser']);
    final items = (json['items'] ?? json['vendorReturnItems']) as List? ?? const [];
    return VendorReturnRecord(
      id: json['id']?.toString() ?? '',
      returnCode: json['returnCode']?.toString() ?? '',
      supplierName: supplier['name']?.toString() ?? '—',
      createdAt: DateTime.tryParse('${json['createdAt']}'),
      createdByName: createdBy['fullName']?.toString() ?? '—',
      totalReturnValue: (json['totalReturnValue'] as num?)?.toDouble(),
      receiptCode: receipt['receiptCode']?.toString(),
      items: items.whereType<Map<String, dynamic>>().map(VendorReturnLine.fromJson).toList(),
    );
  }
}
