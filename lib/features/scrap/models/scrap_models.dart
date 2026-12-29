// Models for F08 — Scrap Management.
// The shapes mirror `abc-frontend/src/types/scrap.ts` and
// `abc-backend/src/modules/inventory/services/scrap.service.ts`.

enum ScrapStatus {
  pending,
  completed,
  rejected,
  cancelled;

  static ScrapStatus fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'COMPLETED':
        return ScrapStatus.completed;
      case 'REJECTED':
        return ScrapStatus.rejected;
      case 'CANCELLED':
        return ScrapStatus.cancelled;
      default:
        return ScrapStatus.pending;
    }
  }

  String get code {
    switch (this) {
      case ScrapStatus.pending:
        return 'PENDING';
      case ScrapStatus.completed:
        return 'COMPLETED';
      case ScrapStatus.rejected:
        return 'REJECTED';
      case ScrapStatus.cancelled:
        return 'CANCELLED';
    }
  }

  String get label {
    switch (this) {
      case ScrapStatus.pending:
        return 'Chờ duyệt';
      case ScrapStatus.completed:
        return 'Đã duyệt';
      case ScrapStatus.rejected:
        return 'Bị từ chối';
      case ScrapStatus.cancelled:
        return 'Đã hủy bỏ';
    }
  }
}

enum ScrapScope {
  lotExpired,
  defectiveUnits,
  sellableUnits;

  String get code => switch (this) {
    lotExpired => 'LOT_EXPIRED',
    defectiveUnits => 'DEFECTIVE_UNITS',
    sellableUnits => 'SELLABLE_UNITS',
  };

  String get label => switch (this) {
    lotExpired => 'Toàn bộ lô hết hạn',
    defectiveUnits => 'Hàng lỗi',
    sellableUnits => 'Hàng tồn lâu ngày',
  };

  static ScrapScope fromCode(String? code) => switch (code) {
    'DEFECTIVE_UNITS' => defectiveUnits,
    'SELLABLE_UNITS' => sellableUnits,
    _ => lotExpired,
  };

  List<ScrapCauseCode> get causes => switch (this) {
    lotExpired => [ScrapCauseCode.expired],
    defectiveUnits => [ScrapCauseCode.damaged, ScrapCauseCode.qualityFail],
    sellableUnits => [ScrapCauseCode.oldStock],
  };
}

/// Which pool of stock the scrap comes from.
enum ScrapSource {
  damagedStock,
  sellableStock;

  static ScrapSource fromCode(String? code) {
    return (code ?? '').toUpperCase() == 'DAMAGED_STOCK'
        ? ScrapSource.damagedStock
        : ScrapSource.sellableStock;
  }

  String get code {
    switch (this) {
      case ScrapSource.damagedStock:
        return 'DAMAGED_STOCK';
      case ScrapSource.sellableStock:
        return 'SELLABLE_STOCK';
    }
  }

  String get label {
    switch (this) {
      case ScrapSource.damagedStock:
        return 'Hàng hư hỏng';
      case ScrapSource.sellableStock:
        return 'Hàng có thể bán';
    }
  }
}

/// The reason codes the Owner can pick when rejecting a scrap order.
enum RejectionReasonCode {
  wrongQuantity,
  photoUnclear,
  notRemovedFromShelf,
  other;

  static RejectionReasonCode? fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'WRONG_QUANTITY':
        return RejectionReasonCode.wrongQuantity;
      case 'PHOTO_UNCLEAR':
        return RejectionReasonCode.photoUnclear;
      case 'NOT_REMOVED_FROM_SHELF':
        return RejectionReasonCode.notRemovedFromShelf;
      case 'OTHER':
        return RejectionReasonCode.other;
      default:
        return null;
    }
  }

  String get code {
    switch (this) {
      case RejectionReasonCode.wrongQuantity:
        return 'WRONG_QUANTITY';
      case RejectionReasonCode.photoUnclear:
        return 'PHOTO_UNCLEAR';
      case RejectionReasonCode.notRemovedFromShelf:
        return 'NOT_REMOVED_FROM_SHELF';
      case RejectionReasonCode.other:
        return 'OTHER';
    }
  }

  String get label {
    switch (this) {
      case RejectionReasonCode.wrongQuantity:
        return 'Số lượng không đúng';
      case RejectionReasonCode.photoUnclear:
        return 'Ảnh không rõ ràng';
      case RejectionReasonCode.notRemovedFromShelf:
        return 'Hàng chưa được gỡ khỏi kệ';
      case RejectionReasonCode.other:
        return 'Lý do khác';
    }
  }
}

/// The cause of the loss, as stated in the disposal dossier (Nghị định 320/2025/NĐ-CP).
enum ScrapCauseCode {
  expired,
  damaged,
  damagedTransit,
  qualityFail,
  oldStock;

  static const selectable = [expired, oldStock, damaged, qualityFail];

  bool get needsDetail => this == damaged || this == qualityFail;

  static ScrapCauseCode? fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'EXPIRED':
        return ScrapCauseCode.expired;
      case 'DAMAGED':
        return ScrapCauseCode.damaged;
      case 'DAMAGED_TRANSIT':
        return ScrapCauseCode.damagedTransit;
      case 'QUALITY_FAIL':
        return ScrapCauseCode.qualityFail;
      case 'OLD_STOCK':
        return ScrapCauseCode.oldStock;
      default:
        return null;
    }
  }

  String get code {
    switch (this) {
      case ScrapCauseCode.expired:
        return 'EXPIRED';
      case ScrapCauseCode.damaged:
        return 'DAMAGED';
      case ScrapCauseCode.damagedTransit:
        return 'DAMAGED_TRANSIT';
      case ScrapCauseCode.qualityFail:
        return 'QUALITY_FAIL';
      case ScrapCauseCode.oldStock:
        return 'OLD_STOCK';
    }
  }

  String get label {
    switch (this) {
      case ScrapCauseCode.expired:
        return 'Hết hạn sử dụng';
      case ScrapCauseCode.damaged:
        return 'Hư hỏng';
      case ScrapCauseCode.damagedTransit:
        return 'Hư hỏng trong vận chuyển';
      case ScrapCauseCode.oldStock:
        return 'Tồn kho lâu ngày';
      default:
        return 'Hư hỏng';
    }
  }
}

/// How the goods are destroyed.
///
/// The list follows Điều 4 Thông tư 173/2013/TT-BTC: hủy đốt, hủy chôn, biện pháp cơ học và
/// hình thức khác theo quy định pháp luật (vứt rác).
enum DisposalMethod {
  incineration,
  burial,
  landfill,
  mechanical,
  chemical,
  contractor;

  /// The methods the staff may choose from. Chemical and contractor are kept in the enum so an
  /// order raised before they were taken off the list still shows its own method.
  static const List<DisposalMethod> selectable = [
    DisposalMethod.incineration,
    DisposalMethod.burial,
    DisposalMethod.landfill,
    DisposalMethod.mechanical,
  ];

  static DisposalMethod? fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'INCINERATION':
        return DisposalMethod.incineration;
      case 'BURIAL':
        return DisposalMethod.burial;
      case 'LANDFILL':
        return DisposalMethod.landfill;
      case 'MECHANICAL':
        return DisposalMethod.mechanical;
      case 'CHEMICAL':
        return DisposalMethod.chemical;
      case 'CONTRACTOR':
        return DisposalMethod.contractor;
      default:
        return null;
    }
  }

  String get code {
    switch (this) {
      case DisposalMethod.incineration:
        return 'INCINERATION';
      case DisposalMethod.burial:
        return 'BURIAL';
      case DisposalMethod.landfill:
        return 'LANDFILL';
      case DisposalMethod.mechanical:
        return 'MECHANICAL';
      case DisposalMethod.chemical:
        return 'CHEMICAL';
      case DisposalMethod.contractor:
        return 'CONTRACTOR';
    }
  }

  String get label {
    switch (this) {
      case DisposalMethod.incineration:
        return 'Đốt cháy';
      case DisposalMethod.burial:
        return 'Chôn lấp';
      case DisposalMethod.landfill:
        return 'Vứt rác';
      case DisposalMethod.mechanical:
        return 'Biện pháp cơ học';
      case DisposalMethod.chemical:
        return 'Sử dụng hóa chất';
      case DisposalMethod.contractor:
        return 'Thuê đơn vị tiêu hủy';
    }
  }
}

/// Limits enforced by the backend (`scrap-image.service.ts`).
const int maxScrapImages = 10;
const int maxScrapImageBytes = 5 * 1024 * 1024;
const List<String> allowedScrapImageTypes = [
  'image/jpeg',
  'image/png',
  'image/webp',
];

/// Checks the file header, not the extension, so a renamed file is still rejected.
bool hasSupportedImageSignature(List<int> bytes) {
  final jpeg = bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff;
  final png = bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0d &&
      bytes[5] == 0x0a &&
      bytes[6] == 0x1a &&
      bytes[7] == 0x0a;
  final webp = bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
  return jpeg || png || webp;
}

/// A person attached to a scrap order.
class ScrapUser {
  final String id;
  final String fullName;
  final String email;

  const ScrapUser({
    required this.id,
    required this.fullName,
    required this.email,
  });

  factory ScrapUser.fromJson(Map<String, dynamic> json) {
    return ScrapUser(
      id: json['id']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
    );
  }
}

/// The SKU of a scrap order.
class ScrapVariant {
  final String id;
  final String sku;
  final String productName;
  final double costPrice;

  const ScrapVariant({
    required this.id,
    required this.sku,
    required this.productName,
    required this.costPrice,
  });

  factory ScrapVariant.fromJson(Map<String, dynamic> json) {
    final template = (json['template'] as Map<String, dynamic>?) ?? const {};
    return ScrapVariant(
      id: json['id']?.toString() ?? '',
      sku: json['sku']?.toString() ?? '',
      productName: (json['name'] ?? template['name'])?.toString() ?? '',
      costPrice: _toDouble(json['costPrice']),
    );
  }
}

/// The lot item the scrap is taken from.
class ScrapLotItem {
  final String id;
  final DateTime? expirationDate;
  final String status;
  final int? quarantineQty;
  final String lotNumber;

  const ScrapLotItem({
    required this.id,
    this.expirationDate,
    required this.status,
    this.quarantineQty,
    required this.lotNumber,
  });

  factory ScrapLotItem.fromJson(Map<String, dynamic> json) {
    final lot = (json['lot'] as Map<String, dynamic>?) ?? const {};
    return ScrapLotItem(
      id: json['id']?.toString() ?? '',
      expirationDate: _toDate(json['expirationDate']),
      status: json['status']?.toString() ?? '',
      quarantineQty: json['quarantineQty'] == null
          ? null
          : _toInt(json['quarantineQty']),
      lotNumber: lot['lotNumber']?.toString() ?? '',
    );
  }
}

/// A scrap order.
class ScrapOrder {
  final String id;
  final String scrapCode;
  final String variantId;
  final String? lotItemId;
  /// Null when the viewer is not allowed to know it: the second counter counts blind.
  final int? scrapQty;
  final double unitCost;
  final ScrapSource scrapSource;
  final ScrapScope scrapScope;
  /// Whether the units came from the F07 audit-broken pool at creation. Stable after approval.
  final bool fromAudit;
  final String? causeDetail;

  /// The plain-text reason of the loss. The server writes it from the cause code, so staff never
  /// state it themselves.
  final String scrapReason;

  /// The cause of the loss, as recorded in the disposal dossier.
  final ScrapCauseCode? causeCode;

  /// How the goods are destroyed, as recorded in the disposal dossier.
  final DisposalMethod? disposalMethod;

  /// The code of the lot label the staff scanned when the order was raised, like LI-2026-00001.
  /// Null for an order raised without a scan.
  final String? scannedBarcode;

  /// The members of the disposal council, separated by commas.
  final String? witnessNames;

  /// The day the goods were physically destroyed.
  final DateTime? disposalDate;

  /// The amount recovered from an insurer or a third party.
  final double compensatedAmount;

  /// The provision already set aside for this loss.
  final double provisionAmount;

  final ScrapStatus status;
  final double? totalLossValue;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? approvedAt;
  final DateTime? rejectedAt;
  final String? rejectionReasonCode;
  final String? rejectionNote;
  final DateTime? cancelledAt;
  final String? cancelledNote;
  final ScrapVariant variant;
  final ScrapLotItem? lotItem;
  /// The industry of the business (COSMETICS, FASHION, ...), which decides which rows apply.
  final String? businessIndustryType;
  final ScrapUser? createdByUser;
  final ScrapUser? approvedByUser;
  final ScrapUser? rejectedByUser;
  final ScrapUser? cancelledByUser;
  final int imageCount;
  /// The employee the Owner assigned as the independent second counter.
  final String? secondCounterUserId;
  final ScrapUser? secondCounterUser;
  /// PENDING (not answered yet), ACCEPTED or DECLINED.
  final String? secondCounterStatus;
  /// Why the second counter declined.
  final String? secondCounterNote;
  /// The counts sent so far. A staff member only ever receives their own count.
  final List<ScrapOrderCount> counts;
  /// SINGLE / NOT_STARTED / PENDING / AGREED / CONFLICT. Only the Owner receives it.
  final String? countAgreement;
  /// The most either counter may enter: the units the lot still holds.
  final int? maxCountable;
  /// The lot context shown to the second counter: sellable units and broken units waiting.
  final ScrapCountHint? countHint;
  /// The settled quantity the Owner approved (set once the order is COMPLETED).
  final int? approvedQty;
  /// Whose count was approved: CREATOR, SECOND_COUNTER, or null when the two counts agreed.
  final String? countSourceChosen;

  const ScrapOrder({
    required this.id,
    required this.scrapCode,
    required this.variantId,
    this.lotItemId,
    this.scrapQty,
    required this.unitCost,
    required this.scrapSource,
    this.scrapScope = ScrapScope.lotExpired,
    this.fromAudit = false,
    this.causeDetail,
    required this.scrapReason,
    this.causeCode,
    this.disposalMethod,
    this.scannedBarcode,
    this.witnessNames,
    this.disposalDate,
    this.compensatedAmount = 0,
    this.provisionAmount = 0,
    required this.status,
    this.totalLossValue,
    required this.createdBy,
    this.createdAt,
    this.approvedAt,
    this.rejectedAt,
    this.rejectionReasonCode,
    this.rejectionNote,
    this.cancelledAt,
    this.cancelledNote,
    required this.variant,
    this.lotItem,
    this.businessIndustryType,
    this.createdByUser,
    this.approvedByUser,
    this.rejectedByUser,
    this.cancelledByUser,
    this.imageCount = 0,
    this.secondCounterUserId,
    this.secondCounterUser,
    this.secondCounterStatus,
    this.secondCounterNote,
    this.counts = const [],
    this.countAgreement,
    this.maxCountable,
    this.countHint,
    this.approvedQty,
    this.countSourceChosen,
  });

  factory ScrapOrder.fromJson(Map<String, dynamic> json) {
    final variant = (json['variant'] as Map<String, dynamic>?) ?? const {};
    final lotItem = json['lotItem'];
    final count = json['_count'];
    ScrapUser? user(String key) {
      final value = json[key];
      return value is Map<String, dynamic> ? ScrapUser.fromJson(value) : null;
    }

    return ScrapOrder(
      id: json['id']?.toString() ?? '',
      scrapCode: json['scrapCode']?.toString() ?? '',
      variantId: json['variantId']?.toString() ?? '',
      lotItemId: json['lotItemId']?.toString(),
      scrapQty: json['scrapQty'] == null ? null : _toInt(json['scrapQty']),
      unitCost: _toDouble(json['unitCost']),
      scrapSource: ScrapSource.fromCode(json['scrapSource']?.toString()),
      scrapScope: ScrapScope.fromCode(json['scrapScope']?.toString()),
      fromAudit: json['fromAudit'] == true,
      causeDetail: json['causeDetail']?.toString(),
      scrapReason: json['scrapReason']?.toString() ?? '',
      causeCode: ScrapCauseCode.fromCode(json['causeCode']?.toString()),
      disposalMethod: DisposalMethod.fromCode(
        json['disposalMethod']?.toString(),
      ),
      scannedBarcode: json['scannedBarcode']?.toString(),
      witnessNames: json['witnessNames']?.toString(),
      disposalDate: _toDate(json['disposalDate']),
      compensatedAmount: json['compensatedAmount'] == null
          ? 0
          : _toDouble(json['compensatedAmount']),
      provisionAmount: json['provisionAmount'] == null
          ? 0
          : _toDouble(json['provisionAmount']),
      status: ScrapStatus.fromCode(json['status']?.toString()),
      totalLossValue: json['totalLossValue'] == null
          ? null
          : _toDouble(json['totalLossValue']),
      createdBy: json['createdBy']?.toString() ?? '',
      createdAt: _toDate(json['createdAt']),
      approvedAt: _toDate(json['approvedAt']),
      rejectedAt: _toDate(json['rejectedAt']),
      rejectionReasonCode: json['rejectionReasonCode']?.toString(),
      rejectionNote: json['rejectionNote']?.toString(),
      cancelledAt: _toDate(json['cancelledAt']),
      cancelledNote: json['cancelledNote']?.toString(),
      variant: ScrapVariant.fromJson(variant),
      businessIndustryType: (json['business'] as Map<String, dynamic>?)?['industryType']?.toString(),
      lotItem: lotItem is Map<String, dynamic>
          ? ScrapLotItem.fromJson(lotItem)
          : null,
      createdByUser: user('createdByUser'),
      approvedByUser: user('approvedByUser'),
      rejectedByUser: user('rejectedByUser'),
      cancelledByUser: user('cancelledByUser'),
      // Prisma answers a filtered relation count as `{ count: n }`; an unfiltered one as a number.
      imageCount: count is Map<String, dynamic>
          ? _imageCount(count['images'])
          : 0,
      secondCounterUserId: json['secondCounterUserId']?.toString(),
      secondCounterUser: user('secondCounterUser'),
      secondCounterStatus: json['secondCounterStatus']?.toString(),
      secondCounterNote: json['secondCounterNote']?.toString(),
      counts: ((json['counts'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ScrapOrderCount.fromJson)
          .toList(),
      countAgreement: json['countAgreement']?.toString(),
      maxCountable: json['maxCountable'] == null ? null : _toInt(json['maxCountable']),
      countHint: json['countHint'] is Map<String, dynamic>
          ? ScrapCountHint.fromJson(json['countHint'] as Map<String, dynamic>)
          : null,
      approvedQty: json['approvedQty'] == null ? null : _toInt(json['approvedQty']),
      countSourceChosen: json['countSourceChosen']?.toString(),
    );
  }

  static int _imageCount(dynamic value) {
    if (value is num) return value.toInt();
    if (value is Map<String, dynamic>) return _toInt(value['count']);
    return 0;
  }

  /// Null when the viewer may not know the quantity (the second counter counts blind).
  double? get estimatedLoss => scrapQty == null ? null : unitCost * scrapQty!;
}

/// One counter's number on a scrap order.
class ScrapOrderCount {
  final String id;
  final String counterUserId;
  final ScrapUser? counterUser;
  final int countedQty;
  final int countedDamagedQty;
  final String? note;
  final DateTime? submittedAt;

  const ScrapOrderCount({
    required this.id,
    required this.counterUserId,
    this.counterUser,
    required this.countedQty,
    this.countedDamagedQty = 0,
    this.note,
    this.submittedAt,
  });

  factory ScrapOrderCount.fromJson(Map<String, dynamic> json) {
    final user = json['counterUser'];
    return ScrapOrderCount(
      id: json['id']?.toString() ?? '',
      counterUserId: json['counterUserId']?.toString() ?? '',
      counterUser: user is Map<String, dynamic> ? ScrapUser.fromJson(user) : null,
      countedQty: _toInt(json['countedQty']),
      countedDamagedQty: _toInt(json['countedDamagedQty']),
      note: json['note']?.toString(),
      submittedAt: _toDate(json['submittedAt']),
    );
  }
}

/// The lot context the second counter is shown along with the count box.
class ScrapCountHint {
  /// The units currently sellable on the shelf.
  final int maxSellable;
  /// The broken units still waiting in the lot, not written off by this order.
  final int damagedPending;
  /// The broken units an audit count found: offered as the starting number, like the creator gets.
  final int damagedFromAudit;
  /// True when this order counts audit-broken units; false when it counts sellable shelf units.
  final bool fromAudit;
  /// The broken units the order already took off the shelf while it waits for the decision. It
  /// covers the audit share, so it is a maximum with [damagedFromAudit], never a sum.
  final int defectiveQueued;

  const ScrapCountHint({required this.maxSellable, required this.damagedPending, this.damagedFromAudit = 0, bool? fromAudit, this.defectiveQueued = 0})
      : fromAudit = fromAudit ?? damagedFromAudit > 0;

  factory ScrapCountHint.fromJson(Map<String, dynamic> json) {
    return ScrapCountHint(
      maxSellable: _toInt(json['maxSellable']),
      damagedPending: _toInt(json['damagedPending']),
      damagedFromAudit: _toInt(json['damagedFromAudit']),
      fromAudit: json['fromAudit'] is bool ? json['fromAudit'] as bool : null,
      defectiveQueued: _toInt(json['defectiveQueued']),
    );
  }
}

/// An evidence photo of a scrap order.
class ScrapImage {
  final String id;
  final String scrapOrderId;
  final String mimeType;
  final int sizeBytes;
  final String uploadedBy;
  final String uploadedByName;
  final DateTime? createdAt;
  final String? url;

  const ScrapImage({
    required this.id,
    required this.scrapOrderId,
    required this.mimeType,
    required this.sizeBytes,
    required this.uploadedBy,
    required this.uploadedByName,
    this.createdAt,
    this.url,
  });

  factory ScrapImage.fromJson(Map<String, dynamic> json) {
    return ScrapImage(
      id: json['id']?.toString() ?? '',
      scrapOrderId: json['scrapOrderId']?.toString() ?? '',
      mimeType: json['mimeType']?.toString() ?? '',
      sizeBytes: _toInt(json['sizeBytes']),
      uploadedBy: json['uploadedBy']?.toString() ?? '',
      uploadedByName: json['uploadedByName']?.toString() ?? '',
      createdAt: _toDate(json['createdAt']),
      url: json['url']?.toString(),
    );
  }
}

/// A scrap order with its evidence photos.
class ScrapOrderDetail extends ScrapOrder {
  final List<ScrapImage> images;

  const ScrapOrderDetail({
    required super.id,
    required super.scrapCode,
    required super.variantId,
    super.lotItemId,
    super.scrapQty,
    required super.unitCost,
    required     super.scrapSource,
    super.scrapScope,
    super.fromAudit,
    super.causeDetail,
    required super.scrapReason,
    super.causeCode,
    super.disposalMethod,
    super.scannedBarcode,
    super.witnessNames,
    super.disposalDate,
    super.compensatedAmount,
    super.provisionAmount,
    required super.status,
    super.totalLossValue,
    required super.createdBy,
    super.createdAt,
    super.approvedAt,
    super.rejectedAt,
    super.rejectionReasonCode,
    super.rejectionNote,
    super.cancelledAt,
    super.cancelledNote,
    required     super.variant,
    super.lotItem,
    super.businessIndustryType,
    super.createdByUser,
    super.approvedByUser,
    super.rejectedByUser,
    super.cancelledByUser,
    super.imageCount,
    super.secondCounterUserId,
    super.secondCounterUser,
    super.secondCounterStatus,
    super.secondCounterNote,
    super.counts,
    super.countAgreement,
    super.maxCountable,
    super.countHint,
    super.approvedQty,
    super.countSourceChosen,
    required this.images,
  });

  factory ScrapOrderDetail.fromJson(Map<String, dynamic> json) {
    final base = ScrapOrder.fromJson(json);
    final raw = json['images'];
    return ScrapOrderDetail(
      id: base.id,
      scrapCode: base.scrapCode,
      variantId: base.variantId,
      lotItemId: base.lotItemId,
      scrapQty: base.scrapQty,
      unitCost: base.unitCost,
      scrapSource: base.scrapSource,
      scrapScope: base.scrapScope,
      fromAudit: base.fromAudit,
      causeDetail: base.causeDetail,
      scrapReason: base.scrapReason,
      causeCode: base.causeCode,
      disposalMethod: base.disposalMethod,
      scannedBarcode: base.scannedBarcode,
      witnessNames: base.witnessNames,
      disposalDate: base.disposalDate,
      compensatedAmount: base.compensatedAmount,
      provisionAmount: base.provisionAmount,
      status: base.status,
      totalLossValue: base.totalLossValue,
      createdBy: base.createdBy,
      createdAt: base.createdAt,
      approvedAt: base.approvedAt,
      rejectedAt: base.rejectedAt,
      rejectionReasonCode: base.rejectionReasonCode,
      rejectionNote: base.rejectionNote,
      cancelledAt: base.cancelledAt,
      cancelledNote: base.cancelledNote,
      variant: base.variant,
      lotItem: base.lotItem,
      businessIndustryType: base.businessIndustryType,
      createdByUser: base.createdByUser,
      approvedByUser: base.approvedByUser,
      rejectedByUser: base.rejectedByUser,
      cancelledByUser: base.cancelledByUser,
      imageCount: base.imageCount,
      secondCounterUserId: base.secondCounterUserId,
      secondCounterUser: base.secondCounterUser,
      secondCounterStatus: base.secondCounterStatus,
      secondCounterNote: base.secondCounterNote,
      counts: base.counts,
      countAgreement: base.countAgreement,
      maxCountable: base.maxCountable,
      countHint: base.countHint,
      approvedQty: base.approvedQty,
      countSourceChosen: base.countSourceChosen,
      images: raw is List
          ? raw
                .whereType<Map<String, dynamic>>()
                .map(ScrapImage.fromJson)
                .toList()
          : const [],
    );
  }
}

/// The counts shown on the scrap list screen.
class ScrapStatistics {
  final int pendingCount;
  final int completedCount;
  final int rejectedCount;
  final int cancelledCount;
  final double totalLossValue;
  final int damagedStockCount;
  final int sellableStockCount;

  const ScrapStatistics({
    this.pendingCount = 0,
    this.completedCount = 0,
    this.rejectedCount = 0,
    this.cancelledCount = 0,
    this.totalLossValue = 0,
    this.damagedStockCount = 0,
    this.sellableStockCount = 0,
  });

  factory ScrapStatistics.fromJson(Map<String, dynamic> json) {
    final bySource = (json['bySource'] as Map<String, dynamic>?) ?? const {};
    return ScrapStatistics(
      pendingCount: _toInt(json['pendingCount']),
      completedCount: _toInt(json['completedCount']),
      rejectedCount: _toInt(json['rejectedCount']),
      cancelledCount: _toInt(json['cancelledCount']),
      totalLossValue: _toDouble(json['totalLossValue']),
      damagedStockCount: _toInt(bySource['DAMAGED_STOCK']),
      sellableStockCount: _toInt(bySource['SELLABLE_STOCK']),
    );
  }

  /// How many orders the tab of this status holds.
  int countOf(ScrapStatus status) {
    switch (status) {
      case ScrapStatus.pending:
        return pendingCount;
      case ScrapStatus.completed:
        return completedCount;
      case ScrapStatus.rejected:
        return rejectedCount;
      case ScrapStatus.cancelled:
        return cancelledCount;
    }
  }
}

/// One row of the bảng kê xuất nhập tồn the tax dossier must carry.
class DossierLedgerLine {
  final DateTime? date;
  final String transactionType;
  final int quantity;
  final double unitCost;
  final double totalValue;
  final String note;

  const DossierLedgerLine({
    this.date,
    required this.transactionType,
    this.quantity = 0,
    this.unitCost = 0,
    this.totalValue = 0,
    this.note = '',
  });

  factory DossierLedgerLine.fromJson(Map<String, dynamic> json) {
    return DossierLedgerLine(
      date: _toDate(json['date']),
      transactionType: json['transactionType']?.toString() ?? '',
      quantity: _toInt(json['quantity']),
      unitCost: _toDouble(json['unitCost']),
      totalValue: _toDouble(json['totalValue']),
      note: json['note']?.toString() ?? '',
    );
  }
}

/// Step 1 — the disposal council.
class DossierStep1 {
  final String leader;
  final String? accountant;
  /// The third member of the council, after the leader and the representative.
  final String? supervisor;
  final DateTime? createdDate;

  const DossierStep1({
    this.leader = '',
    this.accountant,
    this.supervisor,
    this.createdDate,
  });

  factory DossierStep1.fromJson(Map<String, dynamic> json) {
    return DossierStep1(
      leader: json['leader']?.toString() ?? '',
      accountant: json['accountant']?.toString(),
      supervisor: json['supervisor']?.toString(),
      createdDate: _toDate(json['createdDate']),
    );
  }
}

/// Step 2 — the inspection of the damaged or expired goods.
class DossierStep2 {
  final String productName;
  final String sku;
  final String? lotNumber;
  final DateTime? expiryDate;
  final int quantity;
  final double unitCost;
  final double totalValue;
  final String condition;
  final DateTime? createdDate;

  const DossierStep2({
    this.productName = '',
    this.sku = '',
    this.lotNumber,
    this.expiryDate,
    this.quantity = 0,
    this.unitCost = 0,
    this.totalValue = 0,
    this.condition = '',
    this.createdDate,
  });

  factory DossierStep2.fromJson(Map<String, dynamic> json) {
    return DossierStep2(
      productName: json['productName']?.toString() ?? '',
      sku: json['sku']?.toString() ?? '',
      lotNumber: json['lotNumber']?.toString(),
      expiryDate: _toDate(json['expiryDate']),
      quantity: _toInt(json['quantity']),
      unitCost: _toDouble(json['unitCost']),
      totalValue: _toDouble(json['totalValue']),
      condition: json['condition']?.toString() ?? '',
      createdDate: _toDate(json['createdDate']),
    );
  }
}

/// Step 3 — the decision to scrap.
class DossierStep3 {
  final ScrapCauseCode? causeCode;
  /// What the staff wrote about the damage, for the causes that ask for it.
  final String? causeDetail;
  final DisposalMethod? disposalMethod;
  final String? approvedBy;
  final DateTime? approvedDate;
  final List<String> witnesses;

  const DossierStep3({
    this.causeCode,
    this.causeDetail,
    this.disposalMethod,
    this.approvedBy,
    this.approvedDate,
    this.witnesses = const [],
  });

  factory DossierStep3.fromJson(Map<String, dynamic> json) {
    final raw = json['witnesses'];
    return DossierStep3(
      causeCode: ScrapCauseCode.fromCode(json['causeCode']?.toString()),
      causeDetail: json['causeDetail']?.toString(),
      disposalMethod: DisposalMethod.fromCode(json['disposalMethod']?.toString()),
      approvedBy: json['approvedBy']?.toString(),
      approvedDate: _toDate(json['approvedDate']),
      witnesses: raw is List
          ? raw.map((name) => name.toString()).where((name) => name.isNotEmpty).toList()
          : const [],
    );
  }
}

/// Step 4 — the execution of the disposal.
class DossierStep4 {
  final String status;

  const DossierStep4({this.status = ''});

  factory DossierStep4.fromJson(Map<String, dynamic> json) {
    return DossierStep4(status: json['status']?.toString() ?? '');
  }
}

/// Step 5 — the day the goods were physically destroyed.
class DossierStep5 {
  final DateTime? actualDate;
  final String? confirmedBy;

  const DossierStep5({this.actualDate, this.confirmedBy});

  factory DossierStep5.fromJson(Map<String, dynamic> json) {
    return DossierStep5(
      actualDate: _toDate(json['actualDate']),
      confirmedBy: json['confirmedBy']?.toString(),
    );
  }
}

/// Step 6 — the archive: the bảng kê xuất nhập tồn of the scrapped goods.
class DossierStep6 {
  final List<DossierLedgerLine> bangKeXuatNhapTon;

  const DossierStep6({this.bangKeXuatNhapTon = const []});

  factory DossierStep6.fromJson(Map<String, dynamic> json) {
    final raw = json['bangKeXuatNhapTon'];
    return DossierStep6(
      bangKeXuatNhapTon: raw is List
          ? raw.whereType<Map<String, dynamic>>().map(DossierLedgerLine.fromJson).toList()
          : const [],
    );
  }
}

/// The tax fields of the dossier (Nghị định 320/2025/NĐ-CP, Thông tư 173/2013/TT-BTC).
class DossierTaxFields {
  final String? businessTaxCode;
  final double totalLossValue;
  final double compensatedAmount;
  final double provisionAmount;
  final double deductibleLoss;
  final String taxLegislation;

  const DossierTaxFields({
    this.businessTaxCode,
    this.totalLossValue = 0,
    this.compensatedAmount = 0,
    this.provisionAmount = 0,
    this.deductibleLoss = 0,
    this.taxLegislation = '',
  });

  factory DossierTaxFields.fromJson(Map<String, dynamic> json) {
    return DossierTaxFields(
      businessTaxCode: json['businessTaxCode']?.toString(),
      totalLossValue: _toDouble(json['totalLossValue']),
      compensatedAmount: _toDouble(json['compensatedAmount']),
      provisionAmount: _toDouble(json['provisionAmount']),
      deductibleLoss: _toDouble(json['deductibleLoss']),
      taxLegislation: json['taxLegislation']?.toString() ?? '',
    );
  }
}

/// The disposal dossier as the backend assembles it (`GET /scrap-orders/:id/dossier-report`).
class DisposalDossierReport {
  final String scrapCode;
  final String businessName;
  final String? businessAddress;
  final DossierStep1 step1Council;
  final DossierStep2 step2Inspection;
  final DossierStep3 step3Decision;
  final DossierStep4 step4Execution;
  final DossierStep5 step5Disposal;
  final DossierStep6 step6Archive;
  final DossierTaxFields taxFields;

  const DisposalDossierReport({
    this.scrapCode = '',
    this.businessName = '',
    this.businessAddress,
    this.step1Council = const DossierStep1(),
    this.step2Inspection = const DossierStep2(),
    this.step3Decision = const DossierStep3(),
    this.step4Execution = const DossierStep4(),
    this.step5Disposal = const DossierStep5(),
    this.step6Archive = const DossierStep6(),
    this.taxFields = const DossierTaxFields(),
  });

  factory DisposalDossierReport.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> block(String key) =>
        (json[key] as Map<String, dynamic>?) ?? const {};
    return DisposalDossierReport(
      scrapCode: json['scrapCode']?.toString() ?? '',
      businessName: json['businessName']?.toString() ?? '',
      businessAddress: json['businessAddress']?.toString(),
      step1Council: DossierStep1.fromJson(block('step1_council')),
      step2Inspection: DossierStep2.fromJson(block('step2_inspection')),
      step3Decision: DossierStep3.fromJson(block('step3_decision')),
      step4Execution: DossierStep4.fromJson(block('step4_execution')),
      step5Disposal: DossierStep5.fromJson(block('step5_disposal')),
      step6Archive: DossierStep6.fromJson(block('step6_archive_bangke')),
      taxFields: DossierTaxFields.fromJson(block('tax_fields')),
    );
  }
}

/// The result of approving a scrap order.
class ApproveScrapResult {
  final ScrapOrder? scrapOrder;
  final int inventoryReduced;
  final double lossAmount;
  final bool lotScrapped;
  final bool ledgerCreated;

  const ApproveScrapResult({
    this.scrapOrder,
    this.inventoryReduced = 0,
    this.lossAmount = 0,
    this.lotScrapped = false,
    this.ledgerCreated = false,
  });

  factory ApproveScrapResult.fromJson(Map<String, dynamic> json) {
    final order = json['scrapOrder'];
    return ApproveScrapResult(
      scrapOrder: order is Map<String, dynamic>
          ? ScrapOrder.fromJson(order)
          : null,
      inventoryReduced: _toInt(json['inventoryReduced']),
      lossAmount: _toDouble(json['lossAmount']),
      lotScrapped: json['lotScrapped'] == true,
      ledgerCreated: json['ledgerCreated'] == true,
    );
  }
}

int _toInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

double _toDouble(dynamic value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

DateTime? _toDate(dynamic value) {
  if (value is DateTime) return value;
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}
