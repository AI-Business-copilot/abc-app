import 'dart:math' as math;

int lotInt(dynamic value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;
Map<String, dynamic> lotMap(dynamic value) => value is Map<String, dynamic> ? value : const {};

enum QuarantineReason {
  nearExpiry('NEAR_EXPIRY', 'Cận date'),
  defective('DEFECTIVE', 'Hàng lỗi (không trả NCC)');

  const QuarantineReason(this.code, this.label);
  final String code;
  final String label;
}

class LotReturnInfo {
  LotReturnInfo.fromJson(Map<String, dynamic> json)
      : status = json['status']?.toString() ?? 'NOT_STATED',
        source = json['source']?.toString() ?? 'NONE',
        supplier = lotMap(json['supplier']),
        supplierFrom = json['supplierFrom']?.toString(),
        receipt = lotMap(json['receipt']),
        refundPct = json['refundPct'] as num?,
        minDaysLeft = json['minDaysLeft'] as num?,
        maxDaysLeft = json['maxDaysLeft'] as num?,
        windowStated = json['windowStated'] == true,
        opensOn = json['opensOn']?.toString(),
        deadline = json['deadline']?.toString(),
        minOrderQty = json['minOrderQty'] as num?,
        orderedQty = json['orderedQty'] as num?,
        cap = lotMap(json['cap']),
        returnableQty = lotInt(json['returnableQty']);

  final String status, source;
  final String? supplierFrom, opensOn, deadline;
  final Map<String, dynamic> supplier, receipt, cap;
  final num? refundPct, minDaysLeft, maxDaysLeft, minOrderQty, orderedQty;
  final bool windowStated;
  final int returnableQty;
}

class LotHandling {
  LotHandling.fromJson(Map<String, dynamic> json)
      : lotItemId = json['lotItemId']?.toString() ?? '',
        today = json['today']?.toString() ?? '',
        daysToExpiry = lotInt(json['daysToExpiry']),
        clearanceDays = lotInt(json['clearanceDays']),
        markDays = lotInt(json['markDays']),
        markDate = json['markDate']?.toString(),
        markBy = json['markBy']?.toString() ?? 'SKU',
        stage = json['stage']?.toString() ?? 'BEFORE_MARK',
        stock = lotInt(json['stock']),
        broken = lotInt(json['broken']),
        quarantined = lotInt(json['quarantined']),
        defective = lotInt(json['defective']),
        quarantine = json['quarantine']?.toString() ?? 'NONE',
        handling = json['handling']?.toString() ?? 'QUARANTINE',
        returnInfo = LotReturnInfo.fromJson(lotMap(json['return'])),
        returned = lotMap(json['returned']),
        nextAction = json['nextAction']?.toString() ?? 'NONE';

  final String lotItemId, today, markBy, stage, quarantine, handling, nextAction;
  final String? markDate;
  final int daysToExpiry, clearanceDays, markDays, stock, broken, quarantined, defective;
  final LotReturnInfo returnInfo;
  final Map<String, dynamic> returned;
  int get onShelf => math.max(0, stock - quarantined);
  int get returnedQuantity => lotInt(returned['quantity']);
  bool get canReturnNow => stage != 'EXPIRED' && returnInfo.status == 'ELIGIBLE' && returnInfo.returnableQty > 0;
  bool get canQuarantine => stock > 0 && (quarantine != 'FULL' ||
      (defective < stock && ['ELIGIBLE', 'NOT_YET'].contains(returnInfo.status)));
  int limitFor(QuarantineReason reason) => reason == QuarantineReason.defective
      ? math.max(0, stock - math.max(defective, broken)) : onShelf;
}

/// Quarantine confirmations and return slips share a newest-first timeline.
class LotHistoryEvent {
  LotHistoryEvent.fromJson(Map<String, dynamic> json, {required this.isReturn})
      : id = json['id']?.toString() ?? '',
        quantity = lotInt(json['quantity']),
        totalAfter = lotInt(json['totalAfter']),
        note = json['note']?.toString(),
        reason = json['reason']?.toString() ?? 'NEAR_EXPIRY',
        createdAt = DateTime.tryParse('${json['createdAt']}'),
        createdBy = lotMap(json['createdBy'])['fullName']?.toString() ?? '',
        returnId = json['returnId']?.toString(),
        returnCode = json['returnCode']?.toString(),
        status = json['status']?.toString(),
        supplierName = lotMap(json['supplier'])['name']?.toString();
  final bool isReturn;
  final String id, reason, createdBy;
  final String? note, returnId, returnCode, status, supplierName;
  final DateTime? createdAt;
  final int quantity, totalAfter;
}
