import 'cash_voucher_note.dart';

class CashShiftItem {
  final String id;
  final String status;
  final String openedAt;
  final String closedAt;
  final String openingCash;
  final String actualCash;
  final String expectedCash;
  final String differenceCash;
  final String systemExpectedCash;
  final String cashierName;
  final bool cashDataComplete;
  final int untrackedCashEventCount;

  const CashShiftItem({
    required this.id,
    required this.status,
    required this.openedAt,
    required this.closedAt,
    required this.openingCash,
    required this.actualCash,
    required this.expectedCash,
    required this.differenceCash,
    required this.systemExpectedCash,
    required this.cashierName,
    required this.cashDataComplete,
    required this.untrackedCashEventCount,
  });

  bool get isOpen => status == 'OPEN';

  factory CashShiftItem.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return CashShiftItem(
      id: json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      openedAt: json['openedAt']?.toString() ?? '',
      closedAt: json['closedAt']?.toString() ?? '',
      openingCash: json['openingCash']?.toString() ?? '0',
      actualCash: json['actualCash']?.toString() ?? '',
      expectedCash: json['expectedCash']?.toString() ?? '',
      differenceCash: json['differenceCash']?.toString() ?? '',
      systemExpectedCash: json['systemExpectedCash']?.toString() ?? '',
      cashierName: user['fullName']?.toString() ?? '',
      cashDataComplete: json['cashDataComplete'] as bool? ?? true,
      untrackedCashEventCount:
          (json['untrackedCashEventCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class CashShiftPage {
  final CashShiftItem? currentShift;
  final List<CashShiftItem> shifts;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  const CashShiftPage({
    required this.currentShift,
    required this.shifts,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  factory CashShiftPage.fromJson(Map<String, dynamic> json) {
    final current = json['currentShift'];
    final rawItems = json['shifts'] is List ? json['shifts'] as List : const [];
    final pagination = json['pagination'] is Map<String, dynamic>
        ? json['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return CashShiftPage(
      currentShift: current is Map<String, dynamic>
          ? CashShiftItem.fromJson(current)
          : null,
      shifts: rawItems
          .whereType<Map<String, dynamic>>()
          .map(CashShiftItem.fromJson)
          .toList(),
      page: (pagination['page'] as num?)?.toInt() ?? 1,
      pageSize: (pagination['pageSize'] as num?)?.toInt() ?? 10,
      total: (pagination['total'] as num?)?.toInt() ?? 0,
      totalPages: (pagination['totalPages'] as num?)?.toInt() ?? 1,
    );
  }
}

class CashTransactionItem {
  final String id;
  final String transactionType;
  final String amount;
  final String category;
  final String notes;
  final String recipientOrPayer;
  final String createdAt;
  final String createdByName;

  const CashTransactionItem({
    required this.id,
    required this.transactionType,
    required this.amount,
    required this.category,
    required this.notes,
    required this.recipientOrPayer,
    required this.createdAt,
    required this.createdByName,
  });

  bool get isIn => transactionType == 'IN';

  CashVoucherNote? get structuredNote => CashVoucherNote.tryParse(notes);

  /// Tên loại chi do mobile lưu trong ghi chú; rơi về mã cố định của backend
  /// nếu đây là phiếu cũ hoặc phiếu do web tạo.
  String get categoryLabel {
    final custom = structuredNote?.categoryName;
    if (custom != null && custom.isNotEmpty) return custom;
    return switch (category) {
      'CASH_EXPENSE' => 'Chi tiền mặt',
      'CUSTOMER_REFUND' => 'Hoàn tiền khách',
      'OTHER_IN' => 'Thu khác',
      'OTHER_OUT' => 'Chi khác',
      _ => category.isEmpty ? 'Khác' : category,
    };
  }

  String get displayCounterparty {
    if (recipientOrPayer.isNotEmpty) return recipientOrPayer;
    return structuredNote?.counterparty ?? '';
  }

  String get displayNote => structuredNote?.displayText() ?? notes;

  /// Backend không lưu mã phiếu thủ công; dùng một đoạn ngắn của id để hiển thị.
  String get voucherCode {
    final suffix = id.replaceAll('-', '').length > 8
        ? id.replaceAll('-', '').substring(0, 8).toUpperCase()
        : id.toUpperCase();
    return '${isIn ? 'PT' : 'PC'}-$suffix';
  }

  factory CashTransactionItem.fromJson(Map<String, dynamic> json) {
    final user = json['createdByUser'] is Map<String, dynamic>
        ? json['createdByUser'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return CashTransactionItem(
      id: json['id']?.toString() ?? '',
      transactionType: json['transactionType']?.toString() ?? '',
      amount: json['amount']?.toString() ?? '0',
      category: json['category']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      recipientOrPayer: json['recipientOrPayer']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      createdByName: user['fullName']?.toString() ?? '',
    );
  }
}

class CashTransactionPage {
  final List<CashTransactionItem> items;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  const CashTransactionPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  bool get hasMore => page < totalPages;

  factory CashTransactionPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] is List ? json['items'] as List : const [];
    final pagination = json['pagination'] is Map<String, dynamic>
        ? json['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return CashTransactionPage(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(CashTransactionItem.fromJson)
          .toList(),
      page: (pagination['page'] as num?)?.toInt() ?? 1,
      pageSize: (pagination['pageSize'] as num?)?.toInt() ?? 10,
      total: (pagination['total'] as num?)?.toInt() ?? 0,
      totalPages: (pagination['totalPages'] as num?)?.toInt() ?? 1,
    );
  }
}
