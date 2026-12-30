// Models for F08 — Lot Tracking.
// The shapes mirror `abc-frontend/src/types/scrap.ts` and
// `abc-backend/src/modules/inventory/services/lot.service.ts`.

import 'package:abc_app/features/lots/models/lot_handling.dart';

enum LotStatus {
  healthy,
  warning,
  unusable,
  quarantined,
  scrapped;

  static LotStatus fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'WARNING':
        return LotStatus.warning;
      case 'UNUSABLE':
        return LotStatus.unusable;
      case 'QUARANTINED':
        return LotStatus.quarantined;
      case 'SCRAPPED':
        return LotStatus.scrapped;
      default:
        return LotStatus.healthy;
    }
  }

  String get code {
    switch (this) {
      case LotStatus.healthy:
        return 'HEALTHY';
      case LotStatus.warning:
        return 'WARNING';
      case LotStatus.unusable:
        return 'UNUSABLE';
      case LotStatus.quarantined:
        return 'QUARANTINED';
      case LotStatus.scrapped:
        return 'SCRAPPED';
    }
  }

  String get label {
    switch (this) {
      case LotStatus.healthy:
        return 'Bình thường';
      case LotStatus.warning:
        return 'Sắp hết hạn';
      case LotStatus.unusable:
        return 'Đã hết hạn';
      case LotStatus.quarantined:
        return 'Đang cách ly';
      case LotStatus.scrapped:
        return 'Đã hủy';
    }
  }
}

/// The SKU inside a lot.
class LotVariant {
  final String id;
  final String sku;
  final String productName;
  final String? imageUrl;

  const LotVariant({
    required this.id,
    required this.sku,
    required this.productName,
    this.imageUrl,
  });

  factory LotVariant.fromJson(Map<String, dynamic> json) {
    final template = (json['template'] as Map<String, dynamic>?) ?? const {};
    return LotVariant(
      id: json['id']?.toString() ?? '',
      sku: json['sku']?.toString() ?? '',
      productName: template['name']?.toString() ?? '',
      imageUrl: template['imageUrl']?.toString(),
    );
  }
}

/// Where a lot item physically sits, as the staff read it: "Kệ A2 - Tầng 3 - Ô 04".
class ShelfCellLocation {
  final String id;
  /// The level of the position. Level 1 is the bottom of the shelf.
  final int level;
  /// The position on that level.
  final int slot;
  final String shelfCode;
  final String? shelfName;

  const ShelfCellLocation({
    required this.id,
    required this.level,
    required this.slot,
    required this.shelfCode,
    this.shelfName,
  });

  factory ShelfCellLocation.fromJson(Map<String, dynamic> json) {
    final shelf = (json['shelf'] as Map<String, dynamic>?) ?? const {};
    return ShelfCellLocation(
      id: json['id']?.toString() ?? '',
      level: _toInt(json['level']),
      slot: _toInt(json['slot']),
      shelfCode: shelf['code']?.toString() ?? '',
      shelfName: shelf['name']?.toString(),
    );
  }

  String get label => 'Kệ $shelfCode - Tầng $level - Ô $slot';
}

/// The employee the Owner handed a lot over to, who then files the scrap order.
class ScrapTask {
  final String assignedToUserId;
  final String assignedToUserName;
  final DateTime? assignedAt;

  const ScrapTask({
    required this.assignedToUserId,
    required this.assignedToUserName,
    this.assignedAt,
  });

  factory ScrapTask.fromJson(Map<String, dynamic> json) {
    return ScrapTask(
      assignedToUserId: json['assignedToUserId']?.toString() ?? '',
      assignedToUserName: json['assignedToUserName']?.toString() ?? '',
      assignedAt: _toDate(json['assignedAt']),
    );
  }
}

/// One variant item inside a lot batch. Quarantine and scrap orders act on this row.
class LotItem {
  final String id;
  final String lotId;
  final String variantId;
  final String lotNumber;
  /// The code printed on the lot label and scanned by the staff.
  final String? barcode;
  /// The attribute values of the variant, like "100ml · Đỏ", as the labels print them.
  final String attributeText;
  final DateTime? manufacturingDate;
  final DateTime? expirationDate;
  final String dbStatus;
  final String calculatedStatus;
  final LotStatus effectiveStatus;
  final int daysUntilExpiry;
  final int? quarantineQty;
  final int? quarantineDefectiveQty;
  final DateTime? quarantinedAt;
  final LotVariant variant;
  final int onHand;
  final int damaged;
  /// The part of [damaged] that an F07 stock audit counted as broken.
  final int damagedFromAudit;
  /// The broken units no approved scrap order covers yet, so they can still be scrapped.
  final int damagedAvailable;
  /// The broken units an F07 count found and no approved order covers yet.
  final int damagedFromAuditAvailable;
  /// The units waiting for a scrap decision: off the shelf but not lost yet.
  final int held;
  /// Where the lot sits, or null when it has no location yet.
  final ShelfCellLocation? shelfCell;
  final ScrapOrderLink? scrapOrder;
  /// The server's answer to whether the newest scrap order still blocks a new one. Null when an
  /// older server does not send it, in which case [scrapOrderBlocksNew] falls back to the status.
  final bool? _scrapOrderBlocksNew;
  /// The task the Owner put on this lot, or null when nobody was given the lot.
  final ScrapTask? scrapTask;

  /// True while an F07 audit holds this lot's SKU, so F08 cannot scrap or assign it.
  final bool isLockedForAudit;

  /// The in-progress F07 audit locking this lot, if any.
  final AuditLock? auditLock;

  /// The lot's handling at its expiry mark: return terms, quarantine progress, next step.
  final LotHandling? handling;

  const LotItem({
    required this.id,
    required this.lotId,
    required this.variantId,
    required this.lotNumber,
    this.barcode,
    this.attributeText = '',
    this.manufacturingDate,
    this.expirationDate,
    required this.dbStatus,
    required this.calculatedStatus,
    required this.effectiveStatus,
    required this.daysUntilExpiry,
    this.quarantineQty,
    this.quarantineDefectiveQty,
    this.quarantinedAt,
    required this.variant,
    required this.onHand,
    required this.damaged,
    this.damagedFromAudit = 0,
    int? damagedAvailable,
    int? damagedFromAuditAvailable,
    this.held = 0,
    this.shelfCell,
    this.scrapOrder,
    bool? scrapOrderBlocksNew,
  this.scrapTask,
  this.isLockedForAudit = false,
  this.auditLock,
  this.handling,
  })  : _scrapOrderBlocksNew = scrapOrderBlocksNew,
        damagedAvailable = damagedAvailable ?? damaged,
        damagedFromAuditAvailable = damagedFromAuditAvailable ?? 0;

  factory LotItem.fromJson(Map<String, dynamic> json) {
    final variant = (json['variant'] as Map<String, dynamic>?) ?? const {};
    final order = json['scrapOrder'];
    final shelfCell = json['shelfCell'];
    final task = json['scrapTask'];
    return LotItem(
      id: json['id']?.toString() ?? '',
      lotId: json['lotId']?.toString() ?? '',
      variantId: json['variantId']?.toString() ?? '',
      lotNumber: json['lotNumber']?.toString() ?? '',
      barcode: json['barcode']?.toString(),
      attributeText: json['attributeText']?.toString() ?? '',
      manufacturingDate: _toDate(json['manufacturingDate']),
      expirationDate: _toDate(json['expirationDate']),
      dbStatus: json['dbStatus']?.toString() ?? '',
      calculatedStatus: json['calculatedStatus']?.toString() ?? '',
      effectiveStatus: LotStatus.fromCode(json['effectiveStatus']?.toString()),
      daysUntilExpiry: _toInt(json['daysUntilExpiry']),
      quarantineQty: json['quarantineQty'] == null ? null : _toInt(json['quarantineQty']),
      quarantineDefectiveQty: json['quarantineDefectiveQty'] == null ? null : _toInt(json['quarantineDefectiveQty']),
      quarantinedAt: _toDate(json['quarantinedAt']),
      variant: LotVariant.fromJson(variant),
      onHand: _toInt(json['onHand']),
      damaged: _toInt(json['damaged']),
      damagedFromAudit: _toInt(json['damagedFromAudit']),
      damagedAvailable: json['damagedAvailable'] == null ? null : _toInt(json['damagedAvailable']),
      damagedFromAuditAvailable: json['damagedFromAuditAvailable'] == null ? null : _toInt(json['damagedFromAuditAvailable']),
      held: _toInt(json['held']),
      shelfCell:
          shelfCell is Map<String, dynamic> ? ShelfCellLocation.fromJson(shelfCell) : null,
      scrapOrder: order is Map<String, dynamic> ? ScrapOrderLink.fromJson(order) : null,
      scrapOrderBlocksNew:
          json['scrapOrderBlocksNew'] is bool ? json['scrapOrderBlocksNew'] as bool : null,
      scrapTask: task is Map<String, dynamic> ? ScrapTask.fromJson(task) : null,
      isLockedForAudit: json['isLockedForAudit'] == true,
      auditLock: json['auditLock'] is Map<String, dynamic>
          ? AuditLock.fromJson(json['auditLock'] as Map<String, dynamic>)
          : null,
      handling: json['handling'] is Map<String, dynamic>
          ? LotHandling.fromJson(json['handling'] as Map<String, dynamic>)
          : null,
    );
  }

  /// Units still sellable plus units already marked damaged.
  int get totalStock => onHand + damaged;

  /// True when the goods are expired (or too close to the expiry date to be sold). F08 only
  /// scraps such a lot, and creating the order quarantines the lot on its own.
  bool get isExpired => LotStatus.fromCode(calculatedStatus) == LotStatus.unusable;

  /// True when the newest scrap order still blocks a new one. The server decides, and only a
  /// PENDING order blocks: a rejected or cancelled order is settled, so any staff member can
  /// file a fresh order. Falls back to the status when the server does not send the flag.
  bool get scrapOrderBlocksNew => _scrapOrderBlocksNew ?? (scrapOrder?.status == 'PENDING');
}

/// The active F07 audit (draft or in progress) locking a lot for F08.
class AuditLock {
  final String auditCode;
  final String? status;
  final String? auditName;
  const AuditLock({required this.auditCode, this.status, this.auditName});
  factory AuditLock.fromJson(Map<String, dynamic> json) => AuditLock(
        auditCode: json['auditCode']?.toString() ?? '',
        status: json['status']?.toString(),
        auditName: json['auditName']?.toString(),
      );
  bool get isDraft => status?.toUpperCase() == 'DRAFT';
}

/// A link to the scrap order already raised for a lot item.
class ScrapOrderLink {
  final String id;
  final String scrapCode;
  final String status;
  /// Who filed the order, so the creator may open it from the lot.
  final String? createdBy;
  /// Who was given the second count, so they may open it too.
  final String? secondCounterUserId;

  const ScrapOrderLink({
    required this.id,
    required this.scrapCode,
    required this.status,
    this.createdBy,
    this.secondCounterUserId,
  });

  factory ScrapOrderLink.fromJson(Map<String, dynamic> json) {
    return ScrapOrderLink(
      id: json['id']?.toString() ?? '',
      scrapCode: json['scrapCode']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      createdBy: json['createdBy']?.toString(),
      secondCounterUserId: json['secondCounterUserId']?.toString(),
    );
  }

  /// Vietnamese label for the order status, so the raw code never reaches the user.
  String get statusLabel {
    switch (status.toUpperCase()) {
      case 'COMPLETED':
        return 'Đã duyệt';
      case 'REJECTED':
        return 'Bị từ chối';
      case 'CANCELLED':
        return 'Đã hủy bỏ';
      default:
        return 'Chờ duyệt';
    }
  }
}

/// A batch (product_lots row) with the variant items inside it.
class LotBatch {
  final String id;
  final String lotNumber;
  final List<LotItem> items;

  const LotBatch({
    required this.id,
    required this.lotNumber,
    required this.items,
  });

  factory LotBatch.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return LotBatch(
      id: json['id']?.toString() ?? '',
      lotNumber: json['lotNumber']?.toString() ?? '',
      items: raw is List
          ? raw.whereType<Map<String, dynamic>>().map(LotItem.fromJson).toList()
          : const [],
    );
  }
}

/// One SKU of a product, with the lot items it holds inside the expiry list.
class ProductSkuLots {
  final String id;
  final String sku;
  final List<LotItem> lots;

  const ProductSkuLots({
    required this.id,
    required this.sku,
    this.lots = const [],
  });

  factory ProductSkuLots.fromJson(Map<String, dynamic> json) {
    final raw = json['lots'];
    return ProductSkuLots(
      id: json['id']?.toString() ?? '',
      sku: json['sku']?.toString() ?? '',
      lots: raw is List
          ? raw.whereType<Map<String, dynamic>>().map(LotItem.fromJson).toList()
          : const [],
    );
  }
}

/// One product in the expiry list, with its SKUs and their lots. The tree reads top-down:
/// the staff sees the product first, then the SKU, then the lot that is running out.
class ProductLotGroup {
  final String id;
  final String name;
  final String? imageUrl;
  final List<ProductSkuLots> skus;

  const ProductLotGroup({
    required this.id,
    required this.name,
    this.imageUrl,
    this.skus = const [],
  });

  factory ProductLotGroup.fromJson(Map<String, dynamic> json) {
    final raw = json['skus'];
    return ProductLotGroup(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      imageUrl: json['imageUrl']?.toString(),
      skus: raw is List
          ? raw.whereType<Map<String, dynamic>>().map(ProductSkuLots.fromJson).toList()
          : const [],
    );
  }

  /// Every lot item of the product, SKU by SKU.
  List<LotItem> get allLots => skus.expand((sku) => sku.lots).toList();
}

/// Per-status counts of the expiry list. The counts cover every lot, whatever tab is open.
class LotSummary {
  final int healthy;
  final int warning;
  final int unusable;
  final int quarantined;
  final int scrapped;
  final int total;

  const LotSummary({
    this.healthy = 0,
    this.warning = 0,
    this.unusable = 0,
    this.quarantined = 0,
    this.scrapped = 0,
    this.total = 0,
  });

  factory LotSummary.fromJson(Map<String, dynamic> json) {
    return LotSummary(
      healthy: _toInt(json['healthy']),
      warning: _toInt(json['warning']),
      unusable: _toInt(json['unusable']),
      quarantined: _toInt(json['quarantined']),
      scrapped: _toInt(json['scrapped']),
      total: _toInt(json['total']),
    );
  }

  int countOf(LotStatus status) {
    switch (status) {
      case LotStatus.healthy:
        return healthy;
      case LotStatus.warning:
        return warning;
      case LotStatus.unusable:
        return unusable;
      case LotStatus.quarantined:
        return quarantined;
      case LotStatus.scrapped:
        return scrapped;
    }
  }
}

/// The result of `GET /inventory/lots/expiring`.
class ExpiringLotsResult {
  final List<LotItem> lots;
  final List<LotBatch> batches;
  final List<ProductLotGroup> products;
  final int total;
  final LotSummary summary;
  /// Where the lot asked for by id sits, present only when a focus was requested.
  final LotFocus? focus;

  const ExpiringLotsResult({
    this.lots = const [],
    this.batches = const [],
    this.products = const [],
    this.total = 0,
    this.summary = const LotSummary(),
    this.focus,
  });

  factory ExpiringLotsResult.fromJson(Map<String, dynamic> json) {
    final raw = json['lots'];
    final list = raw is List
        ? raw.whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];
    // The endpoint returns a flat list of lot items, a list of batches (groupBy=lot) or a
    // product tree (groupBy=product). The shape is told apart by the payload itself.
    final isBatched = list.isNotEmpty && list.first['items'] is List;
    final isGrouped = list.isNotEmpty && list.first['skus'] is List;
    return ExpiringLotsResult(
      lots: isBatched || isGrouped
          ? const <LotItem>[]
          : list.map(LotItem.fromJson).toList(),
      batches: isBatched
          ? list.map(LotBatch.fromJson).toList()
          : const <LotBatch>[],
      products: isGrouped
          ? list.map(ProductLotGroup.fromJson).toList()
          : const <ProductLotGroup>[],
      total: _toInt(json['total']),
      summary: LotSummary.fromJson(
        (json['summary'] as Map<String, dynamic>?) ?? const {},
      ),
      focus: json['focus'] is Map<String, dynamic>
          ? LotFocus.fromJson(json['focus'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// Where a lot asked for by id sits in the product tree: the tab holds it (`status`) and the
/// page of that tab, so the screen can open on the right row.
class LotFocus {
  final String lotItemId;
  final bool found;
  final String? status;
  final int? page;
  final String? productId;
  final String? skuId;

  const LotFocus({
    required this.lotItemId,
    required this.found,
    this.status,
    this.page,
    this.productId,
    this.skuId,
  });

  factory LotFocus.fromJson(Map<String, dynamic> json) {
    return LotFocus(
      lotItemId: json['lotItemId']?.toString() ?? '',
      found: json['found'] == true,
      status: json['status']?.toString(),
      page: json['page'] == null ? null : _toInt(json['page']),
      productId: json['productId']?.toString(),
      skuId: json['skuId']?.toString(),
    );
  }

  /// The status as the filter chips know it; null means the default "Cần xử lý" tab.
  LotStatus? get lotStatus => status == null ? null : LotStatus.fromCode(status);
}

int _toInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

DateTime? _toDate(dynamic value) {
  if (value is DateTime) return value;
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}
