import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Tùy chiến lược mobile-only: backend F09 chỉ có danh mục cố định, nên
/// loại chi/người nhận do người dùng thêm mới được lưu trên chính thiết bị
/// và gửi kèm nội dung trong `notes` của phiếu.
class CashCategoryOption {
  final String code;
  final String name;
  final String description;
  final String backendCategory;
  final bool isCustom;

  const CashCategoryOption({
    required this.code,
    required this.name,
    required this.description,
    required this.backendCategory,
    this.isCustom = false,
  });

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'description': description,
        'backendCategory': backendCategory,
      };

  factory CashCategoryOption.fromJson(Map<String, dynamic> json) => CashCategoryOption(
        code: json['code']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        backendCategory: json['backendCategory']?.toString() ?? '',
        isCustom: true,
      );
}

class CashRecipientOption {
  final String name;
  final String phone;

  const CashRecipientOption({required this.name, this.phone = ''});

  Map<String, dynamic> toJson() => {'name': name, 'phone': phone};

  factory CashRecipientOption.fromJson(Map<String, dynamic> json) => CashRecipientOption(
        name: json['name']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
      );

  String get display => phone.isEmpty ? name : '$name · $phone';
}

class CashbookPreferences {
  static const _inCategoriesKey = 'cashbook.custom_in_categories';
  static const _outCategoriesKey = 'cashbook.custom_out_categories';
  static const _recipientsKey = 'cashbook.recipients';

  static const defaultInCategories = [
    CashCategoryOption(
      code: 'OTHER_IN',
      name: 'Thu khác',
      description: 'Khoản thu ngoài bán hàng',
      backendCategory: 'OTHER_IN',
    ),
  ];

  static const defaultOutCategories = [
    CashCategoryOption(
      code: 'CASH_EXPENSE',
      name: 'Chi tiền mặt',
      description: 'Chi phí vận hành, mua sắm nhỏ',
      backendCategory: 'CASH_EXPENSE',
    ),
    CashCategoryOption(
      code: 'CUSTOMER_REFUND',
      name: 'Hoàn tiền khách',
      description: 'Trả lại tiền cho khách hàng',
      backendCategory: 'CUSTOMER_REFUND',
    ),
    CashCategoryOption(
      code: 'OTHER_OUT',
      name: 'Chi khác',
      description: 'Khoản chi ngoài danh mục',
      backendCategory: 'OTHER_OUT',
    ),
  ];

  Future<List<CashCategoryOption>> categories(String direction) async {
    final prefs = await SharedPreferences.getInstance();
    final key = direction == 'IN' ? _inCategoriesKey : _outCategoriesKey;
    final raw = prefs.getStringList(key) ?? const <String>[];
    final custom = raw
        .map((e) {
          try {
            return CashCategoryOption.fromJson(jsonDecode(e) as Map<String, dynamic>);
          } catch (_) {
            return null;
          }
        })
        .whereType<CashCategoryOption>()
        .toList();
    return [
      ...(direction == 'IN' ? defaultInCategories : defaultOutCategories),
      ...custom,
    ];
  }

  Future<void> addCategory(String direction, CashCategoryOption category) async {
    final prefs = await SharedPreferences.getInstance();
    final key = direction == 'IN' ? _inCategoriesKey : _outCategoriesKey;
    final current = prefs.getStringList(key) ?? <String>[];
    final updated = <String>[...current, jsonEncode(category.toJson())];
    await prefs.setStringList(key, updated);
  }

  Future<List<CashRecipientOption>> recipients() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_recipientsKey) ?? const <String>[];
    return raw
        .map((e) {
          try {
            return CashRecipientOption.fromJson(jsonDecode(e) as Map<String, dynamic>);
          } catch (_) {
            return null;
          }
        })
        .whereType<CashRecipientOption>()
        .toList();
  }

  Future<void> addRecipient(CashRecipientOption recipient) async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getStringList(_recipientsKey) ?? <String>[];
    final exists = current.any((raw) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        return decoded['name']?.toString().toLowerCase() == recipient.name.toLowerCase();
      } catch (_) {
        return false;
      }
    });
    if (exists) return;
    await prefs.setStringList(_recipientsKey, [...current, jsonEncode(recipient.toJson())]);
  }
}
