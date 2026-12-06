import 'package:dio/dio.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/network/api_client.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import '../models/cash_voucher.dart';
import 'cashbook_preferences.dart';

/// Danh mục và người nhận lấy từ máy chủ, vẫn có thể dùng bộ nhớ thiết bị khi không có mạng.
class CashbookMeta {
  final List<CashCategoryOption> inCategories;
  final List<CashCategoryOption> outCategories;
  final List<CashRecipientOption> recipients;

  const CashbookMeta({
    required this.inCategories,
    required this.outCategories,
    required this.recipients,
  });

  List<CashCategoryOption> categories(String direction) =>
      direction == 'IN' ? inCategories : outCategories;
}

class CashbookApiService {
  final _dio = ApiClient().dio;
  final _day = DateFormat('yyyy-MM-dd');

  Future<List<CashVoucherItem>> loadVouchers({
    required InvoiceDateRange range,
    String fundType = 'ALL',
    int maxPages = 3,
  }) async {
    final all = <CashVoucherItem>[];
    for (var page = 1; page <= maxPages; page++) {
      final response = await _dio.get(
        '/cashbook/vouchers',
        queryParameters: {
          'fundType': fundType,
          'page': page,
          'pageSize': 100,
          if (range.from != null) 'from': _day.format(range.from!),
          if (range.to != null) 'to': _day.format(range.to!),
        },
      );
      final data = response.data;
      if (data is! Map<String, dynamic>) break;
      final result = CashVoucherPage.fromJson(data);
      all.addAll(result.items);
      if (!result.hasMore) break;
    }
    return all;
  }

  Future<CashVoucherItem> createVoucher(CashVoucherDraft draft) async {
    final response = await _dio.post('/cashbook/vouchers', data: {
      'fundType': draft.fundType,
      'direction': draft.direction,
      'category': draft.categoryName,
      'categoryDescription': draft.categoryDescription,
      'recipientOrPayer': draft.counterparty,
      'phone': draft.phone,
      'amount': draft.amount,
      'notes': draft.note,
    });
    final data = response.data;
    if (data is Map<String, dynamic>) return CashVoucherItem.fromJson(data);
    throw const FormatException('Phản hồi tạo phiếu không hợp lệ.');
  }

  Future<CashbookMeta> loadMeta() async {
    final response = await _dio.get('/cashbook/voucher-meta');
    final data = response.data;
    if (data is! Map<String, dynamic>) throw const FormatException('Danh mục quỹ không hợp lệ.');
    final rawCategories = data['categories'] is Map<String, dynamic>
        ? data['categories'] as Map<String, dynamic>
        : const <String, dynamic>{};
    CashCategoryOption mapCategory(String direction, Map<String, dynamic> json) {
      final code = json['code']?.toString() ?? '';
      return CashCategoryOption(
        code: code,
        name: json['name']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        backendCategory: code.startsWith('CUSTOM')
            ? (direction == 'IN' ? 'OTHER_IN' : 'CASH_EXPENSE')
            : code,
        isCustom: code.startsWith('CUSTOM'),
      );
    }

    List<CashCategoryOption> categories(String direction) {
      final raw = rawCategories[direction] is List ? rawCategories[direction] as List : const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map((e) => mapCategory(direction, e))
          .where((e) => e.name.isNotEmpty)
          .toList();
    }

    final rawRecipients = data['recipients'] is List ? data['recipients'] as List : const [];
    return CashbookMeta(
      inCategories: categories('IN'),
      outCategories: categories('OUT'),
      recipients: rawRecipients
          .whereType<Map<String, dynamic>>()
          .map((e) => CashRecipientOption(
                name: e['name']?.toString() ?? '',
                phone: e['phone']?.toString() ?? '',
              ))
          .where((e) => e.name.isNotEmpty)
          .toList(),
    );
  }

  Future<CashCategoryOption> addCategory(
    String direction,
    String name,
    String description,
  ) async {
    final response = await _dio.post('/cashbook/voucher-categories', data: {
      'direction': direction,
      'name': name,
      'description': description,
    });
    final data = response.data;
    if (data is Map<String, dynamic>) {
      final code = data['code']?.toString() ?? '';
      return CashCategoryOption(
        code: code,
        name: data['name']?.toString() ?? name,
        description: data['description']?.toString() ?? description,
        backendCategory: direction == 'IN' ? 'OTHER_IN' : 'CASH_EXPENSE',
        isCustom: true,
      );
    }
    throw const FormatException('Thêm loại phiếu thất bại.');
  }

  Future<CashRecipientOption> addRecipient(String name, String phone) async {
    final response = await _dio.post('/cashbook/voucher-recipients', data: {
      'name': name,
      'phone': phone,
    });
    final data = response.data;
    if (data is Map<String, dynamic>) {
      return CashRecipientOption(
        name: data['name']?.toString() ?? name,
        phone: data['phone']?.toString() ?? phone,
      );
    }
    throw const FormatException('Thêm người nhận thất bại.');
  }

  String messageOf(Object error) {
    if (error is DioException && error.response?.data is Map<String, dynamic>) {
      final message = (error.response!.data as Map<String, dynamic>)['error']?.toString();
      if (message != null && message.isNotEmpty) return message;
    }
    return 'Không gửi được dữ liệu sổ quỹ. Kiểm tra kết nối máy chủ.';
  }
}
