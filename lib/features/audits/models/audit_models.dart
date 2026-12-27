// Models for F07 — Stock Audit.
// The shapes mirror `abc-frontend/src/types/audit.ts` and the `formatAuditItem`
// payload of `abc-backend/src/modules/inventory/services/audit.service.ts`.

enum AuditType {
  newLots,
  reAudit;

  static AuditType fromCode(String? code) {
    return (code ?? '').toUpperCase() == 'RE_AUDIT'
        ? AuditType.reAudit
        : AuditType.newLots;
  }

  String get code => this == AuditType.reAudit ? 'RE_AUDIT' : 'NEW_LOTS';
}

enum LotMode {
  existing,
  newLot;

  static LotMode fromCode(String? code) {
    return (code ?? '').toUpperCase() == 'NEW'
        ? LotMode.newLot
        : LotMode.existing;
  }

  String get code => this == LotMode.existing ? 'EXISTING' : 'NEW';
}

enum AuditStatus {
  /// The owner is still preparing it: nothing is locked and it can be deleted.
  draft,
  inProgress,
  /// Every row has been counted and is waiting for the owner.
  pendingApproval,
  done,
  cancelled;

  static AuditStatus fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'DRAFT':
        return AuditStatus.draft;
      case 'PENDING_APPROVAL':
        return AuditStatus.pendingApproval;
      case 'DONE':
        return AuditStatus.done;
      case 'CANCELLED':
        return AuditStatus.cancelled;
      default:
        return AuditStatus.inProgress;
    }
  }

  String get code {
    switch (this) {
      case AuditStatus.draft:
        return 'DRAFT';
      case AuditStatus.inProgress:
        return 'IN_PROGRESS';
      case AuditStatus.pendingApproval:
        return 'PENDING_APPROVAL';
      case AuditStatus.done:
        return 'DONE';
      case AuditStatus.cancelled:
        return 'CANCELLED';
    }
  }

  String get label {
    switch (this) {
      case AuditStatus.draft:
        return 'Nháp';
      case AuditStatus.inProgress:
        return 'Đang thực hiện';
      case AuditStatus.pendingApproval:
        return 'Chờ duyệt';
      case AuditStatus.done:
        return 'Hoàn thành';
      case AuditStatus.cancelled:
        return 'Đã hủy';
    }
  }
}

/// What the audit covers. The scope decides which rows the audit gets.
enum AuditScopeType {
  /// Every lot of the shop that still has stock on hand.
  fullStore,
  /// The lots of one category, together with its children.
  category,
  /// The lots that sit on one shelf position.
  shelf,
  manual;

  static AuditScopeType fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'CATEGORY':
        return AuditScopeType.category;
      case 'SHELF':
        return AuditScopeType.shelf;
      case 'MANUAL':
        return AuditScopeType.manual;
      default:
        return AuditScopeType.fullStore;
    }
  }

  String get code {
    switch (this) {
      case AuditScopeType.fullStore:
        return 'FULL_STORE';
      case AuditScopeType.category:
        return 'CATEGORY';
      case AuditScopeType.shelf:
        return 'SHELF';
      case AuditScopeType.manual:
        return 'MANUAL';
    }
  }

  String get label {
    switch (this) {
      case AuditScopeType.fullStore:
        return 'Toàn cửa hàng';
      case AuditScopeType.category:
        return 'Theo danh mục';
      case AuditScopeType.shelf:
        return 'Theo kệ';
      case AuditScopeType.manual:
        return 'Tự chọn dòng kiểm kê';
    }
  }

  /// What the scope does, shown under the picker.
  String get hint {
    switch (this) {
      case AuditScopeType.fullStore:
        return 'Tự sinh dòng cho mọi lô hàng còn tồn kho (bỏ qua lô đã hủy hàng và lô đang cách ly).';
      case AuditScopeType.category:
        return 'Tự sinh dòng cho mọi lô hàng của danh mục (kèm danh mục con), bỏ qua lô đã hủy hàng và lô đang cách ly.';
      case AuditScopeType.shelf:
        return 'Tự sinh dòng cho mọi lô hàng đang nằm trong ô kệ đã chọn, bỏ qua lô đã hủy hàng và lô đang cách ly.';
      case AuditScopeType.manual:
        return 'Bạn tự chọn mặt hàng, SKU và lô cần kiểm kê. Chọn mặt hàng mà không chọn SKU thì lấy hết SKU và lô của mặt hàng đó.';
    }
  }
}

enum AuditItemStatus {
  inProgress,
  pendingApproval,
  approved;

  static AuditItemStatus fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'PENDING_APPROVAL':
        return AuditItemStatus.pendingApproval;
      case 'APPROVED':
        return AuditItemStatus.approved;
      default:
        return AuditItemStatus.inProgress;
    }
  }

  String get code {
    switch (this) {
      case AuditItemStatus.inProgress:
        return 'IN_PROGRESS';
      case AuditItemStatus.pendingApproval:
        return 'PENDING_APPROVAL';
      case AuditItemStatus.approved:
        return 'APPROVED';
    }
  }

  String get label {
    switch (this) {
      case AuditItemStatus.inProgress:
        return 'Đang đếm';
      case AuditItemStatus.pendingApproval:
        return 'Chờ duyệt';
      case AuditItemStatus.approved:
        return 'Đã duyệt';
    }
  }

  /// The label of the row, given the status of the audit it belongs to.
  ///
  /// A row of a draft has not been counted yet: the audit-level status is the gate that blocks
  /// counting, so the row's own status alone would wrongly claim it is being counted.
  String labelForAudit(AuditStatus auditStatus) {
    if (auditStatus == AuditStatus.draft && this == AuditItemStatus.inProgress) {
      return 'Chưa bắt đầu';
    }
    return label;
  }
}

class UserRef {
  final String id;
  final String name;

  const UserRef({required this.id, required this.name});

  factory UserRef.fromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return const UserRef(id: '', name: '');
    return UserRef(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
    );
  }

  bool get isEmpty => id.isEmpty;
}

/// How the two counters of a row relate to each other.
enum CountAgreement {
  /// Only one counter is assigned to the row.
  single,
  /// Two counters are assigned but nobody has sent a count yet.
  notStarted,
  /// Two counters, but only one has sent their count so far.
  pending,
  /// Two counters, both submitted, and the numbers match.
  agreed,
  /// Two counters, both submitted, and the numbers differ. The owner decides.
  conflict;

  static CountAgreement fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'NOT_STARTED':
        return CountAgreement.notStarted;
      case 'PENDING':
        return CountAgreement.pending;
      case 'AGREED':
        return CountAgreement.agreed;
      case 'CONFLICT':
        return CountAgreement.conflict;
      default:
        return CountAgreement.single;
    }
  }

  String get label {
    switch (this) {
      case CountAgreement.single:
        return 'Một người kiểm kê';
      case CountAgreement.notStarted:
        return 'Chưa đếm';
      case CountAgreement.pending:
        return 'Chờ người còn lại';
      case CountAgreement.agreed:
        return 'Hai người khớp';
      case CountAgreement.conflict:
        return 'Hai người khác nhau';
    }
  }
}

/// Limits enforced by the backend (`audit-image.service.ts`).
const int maxAuditImages = 10;
const int maxAuditImageBytes = 5 * 1024 * 1024;

/// An evidence photo of the broken goods one counter found during their count.
class AuditItemCountImage {
  final String id;
  final String countId;
  final String mimeType;
  final int sizeBytes;
  final String uploadedBy;
  final String uploadedByName;
  final DateTime? createdAt;
  /// Short-lived signed link (5 minutes). Null when storage could not sign it.
  final String? url;

  const AuditItemCountImage({
    required this.id,
    required this.countId,
    required this.mimeType,
    required this.sizeBytes,
    required this.uploadedBy,
    required this.uploadedByName,
    this.createdAt,
    this.url,
  });

  factory AuditItemCountImage.fromJson(Map<String, dynamic> json) {
    return AuditItemCountImage(
      id: json['id']?.toString() ?? '',
      countId: json['countId']?.toString() ?? '',
      mimeType: json['mimeType']?.toString() ?? '',
      sizeBytes: _toInt(json['sizeBytes']),
      uploadedBy: json['uploadedBy']?.toString() ?? '',
      uploadedByName: json['uploadedByName']?.toString() ?? '',
      createdAt: _toDate(json['createdAt']),
      url: json['url']?.toString(),
    );
  }
}

/// Where a lot item physically sits, as the staff read it: "Kệ A2 - Tầng 3 - Ô 04".
///
/// The counters need it to find the goods, so it comes with every row of the count.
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

  /// The location as the staff read it out loud.
  String get locationText => 'Kệ $shelfCode - Tầng $level - Ô $slot';
}

/// One counter's independent count on an audit row.
class AuditItemCount {
  final String id;
  final String counterUserId;
  final UserRef? counter;
  final int countedQty;
  final int countedDamagedQty;
  final String? discrepancyReason;
  final DateTime? newLotExpirationDate;
  final DateTime? newLotManufacturingDate;
  final DateTime? submittedAt;
  /// The photos this counter took of the broken goods.
  final List<AuditItemCountImage> images;

  const AuditItemCount({
    required this.id,
    required this.counterUserId,
    this.counter,
    required this.countedQty,
    required this.countedDamagedQty,
    this.discrepancyReason,
    this.newLotExpirationDate,
    this.newLotManufacturingDate,
    this.submittedAt,
    this.images = const [],
  });

  factory AuditItemCount.fromJson(Map<String, dynamic> json) {
    final counter = json['counter'];
    final rawImages = json['images'];
    return AuditItemCount(
      id: json['id']?.toString() ?? '',
      counterUserId: json['counterUserId']?.toString() ?? '',
      counter: counter is Map<String, dynamic> ? UserRef.fromJson(counter) : null,
      countedQty: _toInt(json['countedQty']),
      countedDamagedQty: _toInt(json['countedDamagedQty']),
      discrepancyReason: json['discrepancyReason']?.toString(),
      newLotExpirationDate: _toDate(json['newLotExpirationDate']),
      newLotManufacturingDate: _toDate(json['newLotManufacturingDate']),
      submittedAt: _toDate(json['submittedAt']),
      images: rawImages is List
          ? rawImages
              .whereType<Map<String, dynamic>>()
              .map(AuditItemCountImage.fromJson)
              .toList()
          : const [],
    );
  }

  bool get isSubmitted => submittedAt != null;

  /// The total handed in by this counter: usable quantity plus broken goods.
  int get totalCountedQty => countedQty + countedDamagedQty;
}

/// One counter's own reason and broken goods, so the owner sees both without the row's fields.
class AuditCounterDetail {
  final String counterUserId;
  final UserRef? counter;
  final String? discrepancyReason;
  final int countedDamagedQty;

  const AuditCounterDetail({
    required this.counterUserId,
    this.counter,
    this.discrepancyReason,
    this.countedDamagedQty = 0,
  });

  factory AuditCounterDetail.fromJson(Map<String, dynamic> json) {
    final counter = json['counter'];
    return AuditCounterDetail(
      counterUserId: json['counterUserId']?.toString() ?? '',
      counter: counter is Map<String, dynamic> ? UserRef.fromJson(counter) : null,
      discrepancyReason: json['discrepancyReason']?.toString(),
      countedDamagedQty: _toInt(json['countedDamagedQty']),
    );
  }
}

/// What the owner decided about a row.
enum AuditHistoryAction {
  approved,
  rejected,
  recount;

  static AuditHistoryAction fromCode(String? code) {
    switch (code) {
      case 'APPROVED':
        return AuditHistoryAction.approved;
      case 'REJECTED':
        return AuditHistoryAction.rejected;
      case 'RECOUNT':
        return AuditHistoryAction.recount;
      default:
        return AuditHistoryAction.approved;
    }
  }

  String get code {
    switch (this) {
      case AuditHistoryAction.approved:
        return 'APPROVED';
      case AuditHistoryAction.rejected:
        return 'REJECTED';
      case AuditHistoryAction.recount:
        return 'RECOUNT';
    }
  }

  String get label {
    switch (this) {
      case AuditHistoryAction.approved:
        return 'Đã duyệt';
      case AuditHistoryAction.rejected:
        return 'Đã từ chối';
      case AuditHistoryAction.recount:
        return 'Yêu cầu đếm lại';
    }
  }
}

/// One counter's number at the moment of a history record.
class AuditItemHistoryCount {
  final String id;
  final String counterUserId;
  final UserRef? counter;
  final int countedQty;
  final int countedDamagedQty;
  final String? discrepancyReason;
  final DateTime? newLotExpirationDate;
  final DateTime? newLotManufacturingDate;
  final DateTime? submittedAt;

  const AuditItemHistoryCount({
    required this.id,
    required this.counterUserId,
    this.counter,
    required this.countedQty,
    required this.countedDamagedQty,
    this.discrepancyReason,
    this.newLotExpirationDate,
    this.newLotManufacturingDate,
    this.submittedAt,
  });

  factory AuditItemHistoryCount.fromJson(Map<String, dynamic> json) {
    final counter = json['counter'];
    return AuditItemHistoryCount(
      id: json['id']?.toString() ?? '',
      counterUserId: json['counterUserId']?.toString() ?? '',
      counter: counter is Map<String, dynamic> ? UserRef.fromJson(counter) : null,
      countedQty: _toInt(json['countedQty']),
      countedDamagedQty: _toInt(json['countedDamagedQty']),
      discrepancyReason: json['discrepancyReason']?.toString(),
      newLotExpirationDate: _toDate(json['newLotExpirationDate']),
      newLotManufacturingDate: _toDate(json['newLotManufacturingDate']),
      submittedAt: _toDate(json['submittedAt']),
    );
  }
}

/// One record of a row: what was counted when the owner decided something.
///
/// The numbers are a copy of that moment, so the record does not change when the live row does.
class AuditItemHistory {
  final String id;
  final int revision;
  final AuditHistoryAction action;
  final String? reason;
  final DateTime? createdAt;
  final int snapshotQty;
  final int countedQty;
  final int countedDamagedQty;
  final String? discrepancyReason;
  final DateTime? lotExpirationDate;
  final DateTime? lotManufacturingDate;
  final UserRef? actor;
  final List<AuditItemHistoryCount> counts;
  /// The evidence photos filed under this record.
  final List<AuditItemCountImage> images;

  const AuditItemHistory({
    required this.id,
    required this.revision,
    required this.action,
    this.reason,
    this.createdAt,
    this.snapshotQty = 0,
    this.countedQty = 0,
    this.countedDamagedQty = 0,
    this.discrepancyReason,
    this.lotExpirationDate,
    this.lotManufacturingDate,
    this.actor,
    this.counts = const [],
    this.images = const [],
  });

  factory AuditItemHistory.fromJson(Map<String, dynamic> json) {
    final actor = json['actor'];
    final rawCounts = json['counts'];
    final rawImages = json['images'];
    return AuditItemHistory(
      id: json['id']?.toString() ?? '',
      revision: _toInt(json['revision']),
      action: AuditHistoryAction.fromCode(json['action']?.toString()),
      reason: json['reason']?.toString(),
      createdAt: _toDate(json['createdAt']),
      snapshotQty: _toInt(json['snapshotQty']),
      countedQty: _toInt(json['countedQty']),
      countedDamagedQty: _toInt(json['countedDamagedQty']),
      discrepancyReason: json['discrepancyReason']?.toString(),
      lotExpirationDate: _toDate(json['lotExpirationDate']),
      lotManufacturingDate: _toDate(json['lotManufacturingDate']),
      actor: actor is Map<String, dynamic> ? UserRef.fromJson(actor) : null,
      counts: rawCounts is List
          ? rawCounts
              .whereType<Map<String, dynamic>>()
              .map(AuditItemHistoryCount.fromJson)
              .toList()
          : const [],
      images: rawImages is List
          ? rawImages
              .whereType<Map<String, dynamic>>()
              .map(AuditItemCountImage.fromJson)
              .toList()
          : const [],
    );
  }
}

/// A business member, used as the assignee of an audit row.
class StaffMember {
  final String userId;
  final String fullName;
  final String email;
  final String role;
  final String status;

  const StaffMember({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.role,
    required this.status,
  });

  factory StaffMember.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map<String, dynamic>?) ?? const {};
    return StaffMember(
      userId: user['id']?.toString() ?? '',
      fullName: user['fullName']?.toString() ?? '',
      email: user['email']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
    );
  }

  bool get isAssignable => status == 'ACTIVE' && role != 'OWNER';
}

/// A product (template) the owner picks first in the row editor (`GET /products/list`).
class AuditProductOption {
  final String id;
  final String name;
  final String? imageUrl;

  /// How many active SKUs the product has.
  final int skuCount;
  final bool hasLotTracking;

  const AuditProductOption({
    required this.id,
    required this.name,
    this.imageUrl,
    required this.skuCount,
    required this.hasLotTracking,
  });

  factory AuditProductOption.fromJson(Map<String, dynamic> json) {
    final skus = json['skus'];
    return AuditProductOption(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      imageUrl: json['imageUrl']?.toString(),
      skuCount: skus is List ? skus.length : _toInt(json['variantCount']),
      hasLotTracking: json['hasLotTracking'] == true,
    );
  }
}

/// A SKU option for the owner's row picker (`GET /inventory/variants`).
class VariantOption {
  final String id;
  final String sku;
  final String barcode;
  final String productName;
  final String? imageUrl;
  final bool hasLotTracking;
  final int onHand;
  final String attributeText;

  const VariantOption({
    required this.id,
    required this.sku,
    required this.barcode,
    required this.productName,
    this.imageUrl,
    required this.hasLotTracking,
    required this.onHand,
    required this.attributeText,
  });

  factory VariantOption.fromJson(Map<String, dynamic> json) {
    return VariantOption(
      id: json['id']?.toString() ?? '',
      sku: json['sku']?.toString() ?? '',
      barcode: json['barcode']?.toString() ?? '',
      productName: json['productName']?.toString() ?? '',
      imageUrl: json['imageUrl']?.toString(),
      hasLotTracking: json['hasLotTracking'] == true,
      onHand: _toInt(json['onHand']),
      attributeText: json['attributeText']?.toString() ?? '',
    );
  }

  /// From `GET /products/templates/:id` — the attribute text is a flat join of the values.
  factory VariantOption.fromTemplateJson(
    Map<String, dynamic> json,
    String productName,
  ) {
    final values = (json['variantAttributeValues'] as List?) ?? const [];
    final balances = (json['inventoryBalances'] as List?) ?? const [];
    var onHand = 0;
    for (final balance in balances.whereType<Map<String, dynamic>>()) {
      onHand += _toInt(balance['quantityOnHand']);
    }
    return VariantOption(
      id: json['id']?.toString() ?? '',
      sku: json['sku']?.toString() ?? '',
      barcode: json['barcode']?.toString() ?? '',
      productName: productName,
      hasLotTracking: false,
      onHand: onHand,
      attributeText: values
          .whereType<Map<String, dynamic>>()
          .map((value) => (value['attributeValue'] as Map<String, dynamic>?)?['value']?.toString() ?? '')
          .where((value) => value.isNotEmpty)
          .join(' · '),
    );
  }
}

/// One lot of a variant (`GET /inventory/lots?variantId=`).
class VariantLot {
  final String id;
  final String lotId;
  final String lotNumber;
  /// The code printed on the label of the goods, like LI-2026-00001.
  final String? barcode;
  final DateTime? manufacturingDate;
  final DateTime? expirationDate;
  final int onHand;
  final bool hasOpenScrapOrder;
  final bool isScrapped;
  /// Whether the lot is quarantined, as the server reports it.
  final bool isQuarantined;
  /// The status the lot item carries in the database: HEALTHY, WARNING, UNUSABLE,
  /// QUARANTINED or SCRAPPED.
  final String dbStatus;
  final ScrapOrderRef? scrapOrder;

  const VariantLot({
    required this.id,
    required this.lotId,
    required this.lotNumber,
    this.barcode,
    this.manufacturingDate,
    this.expirationDate,
    required this.onHand,
    required this.hasOpenScrapOrder,
    required this.isScrapped,
    this.isQuarantined = false,
    this.dbStatus = '',
    this.scrapOrder,
  });

  factory VariantLot.fromJson(Map<String, dynamic> json) {
    final order = json['scrapOrder'];
    return VariantLot(
      id: json['id']?.toString() ?? '',
      lotId: json['lotId']?.toString() ?? '',
      lotNumber: json['lotNumber']?.toString() ?? '',
      barcode: json['barcode']?.toString(),
      manufacturingDate: _toDate(json['manufacturingDate']),
      expirationDate: _toDate(json['expirationDate']),
      onHand: _toInt(json['onHand'] ?? json['quantityOnHand']),
      hasOpenScrapOrder: json['hasOpenScrapOrder'] == true,
      isScrapped: json['isScrapped'] == true,
      isQuarantined: json['isQuarantined'] == true,
      dbStatus: json['status']?.toString() ?? '',
      scrapOrder: order is Map<String, dynamic> ? ScrapOrderRef.fromJson(order) : null,
    );
  }

  /// A lot that cannot be put into an audit: scrapped, quarantined, or waiting for a scrap decision.
  bool get isBlocked => hasOpenScrapOrder || isScrapped || isQuarantined;
}

/// A link to the scrap order already raised for a lot.
class ScrapOrderRef {
  final String id;
  final String scrapCode;
  final String status;

  const ScrapOrderRef({
    required this.id,
    required this.scrapCode,
    required this.status,
  });

  factory ScrapOrderRef.fromJson(Map<String, dynamic> json) {
    return ScrapOrderRef(
      id: json['id']?.toString() ?? '',
      scrapCode: json['scrapCode']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
    );
  }
  String get statusLabel {
    switch (status.toUpperCase()) {
      case 'COMPLETED':
        return 'Đã duyệt';
      case 'REJECTED':
        return 'Bị từ chối';
      case 'CANCELLED':
        return 'Đã hủy bỏ';
      case 'PENDING':
        return 'Chờ duyệt';
      default:
        return status;
    }
  }
}

/// The lot item a scanned label points at (`GET /inventory/lot-items/barcode/:barcode`).
///
/// It carries everything the row editor needs to fill one audit row: the SKU, the product, the
/// dates and the stock on hand. The barcode sits on the lot item, so a scan names one row with
/// no need to pick a SKU by hand.
class ScannedLotItem {
  /// The lot item id, which is what an audit row points at.
  final String lotItemId;
  final String? barcode;
  final String lotId;
  final String lotNumber;
  final String variantId;
  final String sku;
  final String variantBarcode;
  final String attributeText;
  final String productId;
  final String productName;
  final String? productImageUrl;
  final bool hasLotTracking;
  final DateTime? manufacturingDate;
  final DateTime? expirationDate;
  final int onHand;
  final String dbStatus;
  final String effectiveStatus;
  final bool isScrapped;
  final bool isQuarantined;

  /// True when a scrap order still blocks the lot from being counted.
  final bool hasOpenScrapOrder;

  const ScannedLotItem({
    required this.lotItemId,
    required this.barcode,
    required this.lotId,
    required this.lotNumber,
    required this.variantId,
    required this.sku,
    required this.variantBarcode,
    required this.attributeText,
    required this.productId,
    required this.productName,
    required this.productImageUrl,
    required this.hasLotTracking,
    required this.manufacturingDate,
    required this.expirationDate,
    required this.onHand,
    required this.dbStatus,
    required this.effectiveStatus,
    required this.isScrapped,
    required this.isQuarantined,
    required this.hasOpenScrapOrder,
  });

  factory ScannedLotItem.fromJson(Map<String, dynamic> json) {
    return ScannedLotItem(
      lotItemId: json['lotItemId']?.toString() ?? '',
      barcode: json['barcode']?.toString(),
      lotId: json['lotId']?.toString() ?? '',
      lotNumber: json['lotNumber']?.toString() ?? '',
      variantId: json['variantId']?.toString() ?? '',
      sku: json['sku']?.toString() ?? '',
      variantBarcode: json['variantBarcode']?.toString() ?? '',
      attributeText: json['attributeText']?.toString() ?? '',
      productId: json['productId']?.toString() ?? '',
      productName: json['productName']?.toString() ?? '',
      productImageUrl: json['productImageUrl']?.toString(),
      hasLotTracking: json['hasLotTracking'] == true,
      manufacturingDate: _toDate(json['manufacturingDate']),
      expirationDate: _toDate(json['expirationDate']),
      onHand: _toInt(json['onHand']),
      dbStatus: json['dbStatus']?.toString() ?? '',
      effectiveStatus: json['effectiveStatus']?.toString() ?? '',
      isScrapped: json['isScrapped'] == true,
      isQuarantined: json['isQuarantined'] == true,
      hasOpenScrapOrder: json['hasOpenScrapOrder'] == true,
    );
  }

  /// A lot that cannot be counted: scrapped, quarantined or waiting for a scrap decision.
  bool get isBlocked => isScrapped || isQuarantined || hasOpenScrapOrder;
}

/// The header of a stock audit.
class StockAudit {
  final String id;
  final String auditCode;
  final AuditType auditType;
  /// What the audit covers. The scope decided which rows the audit got.
  final AuditScopeType scopeType;
  final AuditStatus status;
  final bool isLockedForAudit;
  final DateTime? countStartAt;
  final DateTime? completedAt;
  final String? approvedBy;
  final UserRef? createdBy;
  final int itemCount;
  /// The owner's note on the audit.
  final String? note;
  final String? businessId;
  final String? industryType;
  /// The name of the category the audit covers. Only set when the scope is CATEGORY.
  final String? categoryName;
  /// The shelf position the audit covers, as the staff read it. Only set when the scope is SHELF.
  final String? shelfLabel;
  final List<StockAuditItem> items;

  const StockAudit({
    required this.id,
    required this.auditCode,
    this.auditType = AuditType.newLots,
    required this.scopeType,
    required this.status,
    required this.isLockedForAudit,
    this.countStartAt,
    this.completedAt,
    this.approvedBy,
    this.createdBy,
    required this.itemCount,
    this.note,
    this.businessId,
    this.industryType,
    this.categoryName,
    this.shelfLabel,
    this.items = const [],
  });

  factory StockAudit.fromJson(Map<String, dynamic> json) {
    final createdBy = json['createdBy'];
    final rawItems = json['items'];
    return StockAudit(
      id: json['id']?.toString() ?? '',
      auditCode: json['auditCode']?.toString() ?? '',
      auditType: AuditType.fromCode(json['auditType']?.toString()),
      scopeType: AuditScopeType.fromCode(json['scopeType']?.toString()),
      status: AuditStatus.fromCode(json['status']?.toString()),
      isLockedForAudit: json['isLockedForAudit'] == true,
      countStartAt: _toDate(json['countStartAt']),
      completedAt: _toDate(json['completedAt']),
      approvedBy: json['approvedBy']?.toString(),
      createdBy: createdBy is Map<String, dynamic> ? UserRef.fromJson(createdBy) : null,
      itemCount: _toInt(json['itemCount']),
      note: json['note']?.toString(),
      businessId: json['businessId']?.toString(),
      industryType: json['industryType']?.toString(),
      categoryName: json['categoryName']?.toString(),
      shelfLabel: json['shelfLabel']?.toString(),
      items: rawItems is List
          ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(StockAuditItem.fromJson)
              .toList()
          : const [],
    );
  }
}

/// One row of a stock audit.
class StockAuditItem {
  final String id;
  final String variantId;
  final String sku;
  final String productName;
  final String? imageUrl;
  final String attributeText;
  final String? lotId;
  final String? lotItemId;
  final String? lotNumber;
  final LotMode lotMode;
  final bool isNewLot;
  final DateTime? expirationDate;
  final DateTime? manufacturingDate;
  final DateTime? lotExpirationDate;
  final DateTime? lotManufacturingDate;
  final DateTime? newLotManufacturingDate;
  final bool datesCorrected;
  /// Where the lot physically sits: "Kệ A2 - Tầng 3 - Ô 04". Null when the lot has no position yet.
  final ShelfCellLocation? shelfCell;
  final int snapshotQty;
  final int countedQty;
  /// The broken goods the employee counted. The total is derived: countedQty + countedDamagedQty.
  final int countedDamagedQty;
  final int diffQty;
  final String? discrepancyReason;
  final AuditItemStatus itemStatus;
  final UserRef? assignedTo;
  /// The optional second counter. When set, the row counts twice.
  final UserRef? secondCounter;
  final String? secondCounterUserId;
  /// How the counters relate: SINGLE / NOT_STARTED / PENDING / AGREED / CONFLICT.
  final CountAgreement countAgreement;
  /// The visible counts. A staff member only ever receives their own count.
  final List<AuditItemCount> counts;
  /// The reason and broken goods of every counter. The row's own fields belong to the first one.
  final List<AuditCounterDetail> counterDetails;
  /// The row's history. Only the owner may read it, so a staff member receives an empty list.
  final List<AuditItemHistory> histories;
  final UserRef? createdBy;
  final UserRef? submittedBy;
  final DateTime? submittedAt;
  final UserRef? approvedBy;
  final DateTime? approvedAt;
  final String? rejectionReason;
  final UserRef? rejectedBy;
  final DateTime? rejectedAt;
  /// Which counter's number the owner made official when the two counts disagreed:
  /// `FIRST_COUNTER` or `SECOND_COUNTER`. Null while no choice was made.
  final String? resolvedCountSource;
  /// Id of the counter whose number the owner made official on a conflicting row.
  final String? resolvedCountUserId;
  /// The industry of the shop. It decides whether a lot needs an expiry date.
  final String? industryType;

  const StockAuditItem({
    required this.id,
    required this.variantId,
    required this.sku,
    required this.productName,
    this.imageUrl,
    required this.attributeText,
    this.lotId,
    this.lotItemId,
    this.lotNumber,
    this.lotMode = LotMode.existing,
    this.isNewLot = false,
    this.expirationDate,
    this.manufacturingDate,
    this.lotExpirationDate,
    this.lotManufacturingDate,
    this.newLotManufacturingDate,
    required this.datesCorrected,
    this.shelfCell,
    required this.snapshotQty,
    required this.countedQty,
    required this.countedDamagedQty,
    required this.diffQty,
    this.discrepancyReason,
    required this.itemStatus,
    this.assignedTo,
    this.secondCounter,
    this.secondCounterUserId,
    required this.countAgreement,
    this.counts = const [],
    this.counterDetails = const [],
    this.histories = const [],
    this.createdBy,
    this.submittedBy,
    this.submittedAt,
    this.approvedBy,
    this.approvedAt,
    this.rejectionReason,
    this.rejectedBy,
    this.rejectedAt,
    this.resolvedCountSource,
    this.resolvedCountUserId,
    this.industryType,
  });

  factory StockAuditItem.fromJson(Map<String, dynamic> json) {
    UserRef? person(String key) {
      final value = json[key];
      return value is Map<String, dynamic> ? UserRef.fromJson(value) : null;
    }

    final rawCounts = (json['counts'] as List?) ?? const [];
    final rawCounterDetails = (json['counterDetails'] as List?) ?? const [];
    final rawHistories = (json['histories'] as List?) ?? const [];

    return StockAuditItem(
      id: json['id']?.toString() ?? '',
      variantId: json['variantId']?.toString() ?? '',
      sku: json['sku']?.toString() ?? '',
      productName: json['productName']?.toString() ?? '',
      imageUrl: json['imageUrl']?.toString(),
      attributeText: json['attributeText']?.toString() ?? '',
      lotId: json['lotId']?.toString(),
      lotItemId: json['lotItemId']?.toString(),
      lotNumber: json['lotNumber']?.toString(),
      lotMode: LotMode.fromCode(json['lotMode']?.toString()),
      isNewLot: json['isNewLot'] == true,
      expirationDate: _toDate(json['expirationDate']),
      manufacturingDate: _toDate(json['manufacturingDate']),
      lotExpirationDate: _toDate(json['lotExpirationDate']),
      lotManufacturingDate: _toDate(json['lotManufacturingDate']),
      newLotManufacturingDate: _toDate(json['newLotManufacturingDate']),
      datesCorrected: json['datesCorrected'] == true,
      shelfCell: json['shelfCell'] is Map<String, dynamic>
          ? ShelfCellLocation.fromJson(json['shelfCell'] as Map<String, dynamic>)
          : null,
      snapshotQty: _toInt(json['snapshotQty']),
      countedQty: _toInt(json['countedQty']),
      countedDamagedQty: _toInt(json['countedDamagedQty']),
      diffQty: _toInt(json['diffQty']),
      discrepancyReason: json['discrepancyReason']?.toString(),
      itemStatus: AuditItemStatus.fromCode(json['itemStatus']?.toString()),
      assignedTo: person('assignedTo'),
      secondCounter: person('secondCounter'),
      secondCounterUserId: json['secondCounterUserId']?.toString(),
      countAgreement: CountAgreement.fromCode(json['countAgreement']?.toString()),
      counts: rawCounts
          .whereType<Map<String, dynamic>>()
          .map(AuditItemCount.fromJson)
          .toList(),
      counterDetails: rawCounterDetails
          .whereType<Map<String, dynamic>>()
          .map(AuditCounterDetail.fromJson)
          .toList(),
      histories: rawHistories
          .whereType<Map<String, dynamic>>()
          .map(AuditItemHistory.fromJson)
          .toList(),
      createdBy: person('createdBy'),
      submittedBy: person('submittedBy'),
      submittedAt: _toDate(json['submittedAt']),
      approvedBy: person('approvedBy'),
      approvedAt: _toDate(json['approvedAt']),
      rejectionReason: json['rejectionReason']?.toString(),
      rejectedBy: person('rejectedBy'),
      rejectedAt: _toDate(json['rejectedAt']),
      resolvedCountSource: json['resolvedCountSource']?.toString(),
      resolvedCountUserId: json['resolvedCountUserId']?.toString(),
      industryType: json['industryType']?.toString(),
    );
  }

  int get computedDiff => countedQty - snapshotQty;

  /// The difference between the counted quantity and the system quantity, or null when the row
  /// has no settled number yet.
  ///
  /// A row only carries a real figure once the number is agreed:
  ///   - PENDING_APPROVAL / APPROVED — the number the owner approves.
  ///   - AGREED — both counters submitted and their numbers match.
  ///   - NOT_STARTED / PENDING / CONFLICT — the counters have not settled on a number, so the
  ///     row's counted quantity is still the empty starting value. Comparing it with the
  ///     snapshot would report a difference that nobody measured.
  ///   - SINGLE — the one employee's own number, but only once they saved it.
  ///
  /// This mirrors `resolveAuditDiff` of `abc-frontend/src/pages/inventory/audit/audit-diff.ts`.
  int? get resolvedDiff {
    if (itemStatus == AuditItemStatus.pendingApproval ||
        itemStatus == AuditItemStatus.approved) {
      return computedDiff;
    }
    switch (countAgreement) {
      case CountAgreement.agreed:
        return computedDiff;
      case CountAgreement.notStarted:
      case CountAgreement.pending:
      case CountAgreement.conflict:
        return null;
      case CountAgreement.single:
        return counts.isNotEmpty ? computedDiff : null;
    }
  }

  /// The difference as it is shown: a dash when the row has no number yet.
  String get resolvedDiffText {
    final diff = resolvedDiff;
    if (diff == null) return '—';
    return '${diff >= 0 ? '+' : ''}$diff';
  }

  /// The total handed in: the usable quantity plus the broken goods. Derived, never stored.
  int get totalCountedQty => countedQty + countedDamagedQty;

  /// The row's counters: the employee it was assigned to and the second counter.
  ///
  /// Both people are always listed, even when one of them has not counted yet. A staff member
  /// receives only their own count from the server, so the other person shows without numbers,
  /// which keeps the second count blind.
  List<_CounterRow> get counterRows {
    final people = <UserRef?>[
      assignedTo,
      secondCounter,
    ].whereType<UserRef>().toList();

    return people.map((person) {
      AuditItemCount? count;
      for (final c in counts) {
        if (c.counterUserId == person.id) {
          count = c;
          break;
        }
      }
      return _CounterRow(
        id: person.id,
        name: person.name,
        count: count,
        countId: count?.id,
      );
    }).toList();
  }
}

/// One of the row's counters, with their count when they have already counted.
class _CounterRow {
  final String id;
  final String name;
  final AuditItemCount? count;

  /// The id of the count, needed to fetch the signed links of its photos.
  final String? countId;

  const _CounterRow({
    required this.id,
    required this.name,
    this.count,
    this.countId,
  });

  bool get hasCount => count != null;
  int? get countedQty => count?.countedQty;
  int? get countedDamagedQty => count?.countedDamagedQty;
  bool get isSubmitted => count?.isSubmitted ?? false;
  /// When this counter pressed "Gửi duyệt": null while they still owe a count.
  DateTime? get submittedAt => count?.submittedAt;
  List<AuditItemCountImage> get images => count?.images ?? const [];
}

/// The result of approving a single audit item.
class ApproveItemResult {
  final String id;
  final AuditItemStatus itemStatus;
  final DateTime? approvedAt;
  final bool auditAutoApplied;

  const ApproveItemResult({
    required this.id,
    required this.itemStatus,
    this.approvedAt,
    required this.auditAutoApplied,
  });

  factory ApproveItemResult.fromJson(Map<String, dynamic> json) {
    return ApproveItemResult(
      id: json['id']?.toString() ?? '',
      itemStatus: AuditItemStatus.fromCode(json['itemStatus']?.toString()),
      approvedAt: _toDate(json['approvedAt']),
      auditAutoApplied: json['auditAutoApplied'] == true,
    );
  }
}

/// Pagination envelope used by the audit endpoints.
class PaginationInfo {
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  const PaginationInfo({
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  factory PaginationInfo.fromJson(Map<String, dynamic> json) {
    return PaginationInfo(
      page: _toInt(json['page'], fallback: 1),
      pageSize: _toInt(json['pageSize'], fallback: 20),
      total: _toInt(json['total']),
      totalPages: _toInt(json['totalPages'], fallback: 1),
    );
  }

  static const empty = PaginationInfo(page: 1, pageSize: 20, total: 0, totalPages: 1);
}

/// A row the owner creates: an employee, a SKU and the lot item it counts.
class AuditItemAssignment {
  final String assignedToUserId;
  final String variantId;
  final String lotItemId;
  /// The second counter. Required: every row is counted by two people.
  final String secondCounterUserId;

  const AuditItemAssignment({
    required this.assignedToUserId,
    required this.variantId,
    required this.lotItemId,
    required this.secondCounterUserId,
  });

  Map<String, dynamic> toJson() => {
        'assignedToUserId': assignedToUserId,
        'variantId': variantId,
        'lotItemId': lotItemId,
        'secondCounterUserId': secondCounterUserId,
      };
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
