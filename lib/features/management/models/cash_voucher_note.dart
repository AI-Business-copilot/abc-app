import 'dart:convert';

/// Backend CashTransaction chỉ có `notes` và danh mục cố định (F09).
/// Để mobile vẫn ghi được tên loại chi tùy biến, mô tả và người nhận,
/// app lưu một JSON nhỏ ngay trong `notes` với prefix riêng. Khi đọc lại,
/// các màn hình sẽ ưu tiên giải mã JSON; dữ liệu cũ vẫn hiển thị bình thường.
class CashVoucherNote {
  static const prefix = 'ABC1:';

  final String direction;
  final String categoryName;
  final String categoryDescription;
  final String counterparty;
  final String phone;
  final String note;

  const CashVoucherNote({
    required this.direction,
    required this.categoryName,
    this.categoryDescription = '',
    this.counterparty = '',
    this.phone = '',
    this.note = '',
  });

  String encode() => prefix + jsonEncode({
        'direction': direction,
        'categoryName': categoryName,
        'categoryDescription': categoryDescription,
        'counterparty': counterparty,
        'phone': phone,
        'note': note,
      });

  static CashVoucherNote? tryParse(Object? raw) {
    if (raw == null) return null;
    final text = raw.toString().trim();
    if (!text.startsWith(prefix)) return null;
    try {
      final decoded = jsonDecode(text.substring(prefix.length));
      if (decoded is! Map<String, dynamic>) return null;
      return CashVoucherNote(
        direction: decoded['direction']?.toString() ?? '',
        categoryName: decoded['categoryName']?.toString() ?? '',
        categoryDescription: decoded['categoryDescription']?.toString() ?? '',
        counterparty: decoded['counterparty']?.toString() ?? '',
        phone: decoded['phone']?.toString() ?? '',
        note: decoded['note']?.toString() ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  /// Ghi chú hiển thị cho người dùng, không để lộ JSON định dạng nội bộ.
  String displayText() {
    final parts = <String>[
      if (note.isNotEmpty) note,
      if (categoryDescription.isNotEmpty) 'Mô tả: $categoryDescription',
    ];
    return parts.join(' · ');
  }
}
