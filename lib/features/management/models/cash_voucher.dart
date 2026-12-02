import 'package:abc_app/core/utils/money_format.dart';

/// Phiếu thu/chi do backend /cashbook lưu, gồm cả quỹ ngân hàng.
class CashVoucherItem {
  final String id;
  final String code;
  final String fundType;
  final String direction;
  final String category;
  final String categoryDescription;
  final String counterparty;
  final String phone;
  final String amount;
  final String notes;
  final String status;
  final String createdAt;

  const CashVoucherItem({
    required this.id,
    required this.code,
    required this.fundType,
    required this.direction,
    required this.category,
    required this.categoryDescription,
    required this.counterparty,
    required this.phone,
    required this.amount,
    required this.notes,
    required this.status,
    required this.createdAt,
  });

  int get amountCents => decimalMoneyToCents(amount);

  bool get isBank => fundType.toUpperCase() == 'BANK';
  bool get isIn => direction.toUpperCase() == 'IN';

  String get displayCategory =>
      categoryDescription.trim().isEmpty ? category : categoryDescription.trim();

  String get displayCounterparty {
    if (counterparty.trim().isEmpty) return 'Không ghi rõ';
    return phone.trim().isEmpty ? counterparty.trim() : '${counterparty.trim()} · ${phone.trim()}';
  }

  factory CashVoucherItem.fromJson(Map<String, dynamic> json) => CashVoucherItem(
        id: json['id']?.toString() ?? '',
        code: json['code']?.toString() ?? '',
        fundType: json['fundType']?.toString() ?? 'CASH',
        direction: json['direction']?.toString() ?? 'IN',
        category: json['category']?.toString() ?? '',
        categoryDescription: json['categoryDescription']?.toString() ?? '',
        counterparty: json['recipientOrPayer']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        amount: json['amount']?.toString() ?? '0.00',
        notes: json['notes']?.toString() ?? '',
        status: json['status']?.toString() ?? 'COMPLETED',
        createdAt: json['createdAt']?.toString() ?? '',
      );
}

class CashVoucherPage {
  final List<CashVoucherItem> items;
  final int total;

  const CashVoucherPage({this.items = const [], this.total = 0});

  bool get hasMore => items.length < total;

  factory CashVoucherPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'] is List ? json['items'] as List : const [];
    final pagination = json['pagination'] is Map<String, dynamic>
        ? json['pagination'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return CashVoucherPage(
      items: raw.whereType<Map<String, dynamic>>().map(CashVoucherItem.fromJson).toList(),
      total: (pagination['total'] as num?)?.toInt() ?? raw.length,
    );
  }
}

/// Dữ liệu form phiếu thu/chi gửi lên backend. `categoryCode` vẫn được giữ để
/// ghi vào ca tiền mặt khi API /cashbook chưa sẵn sàng.
class CashVoucherDraft {
  final String direction;
  final String fundType;
  final String categoryCode;
  final String categoryName;
  final String categoryDescription;
  final String counterparty;
  final String phone;
  final String amount;
  final String note;

  const CashVoucherDraft({
    required this.direction,
    required this.fundType,
    required this.categoryCode,
    required this.categoryName,
    required this.categoryDescription,
    required this.counterparty,
    required this.phone,
    required this.amount,
    required this.note,
  });
}
