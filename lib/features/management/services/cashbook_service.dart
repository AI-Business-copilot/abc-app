import 'package:dio/dio.dart';
import 'package:abc_app/core/network/api_client.dart';
import '../models/cashbook_model.dart';

class CashbookService {
  final _dio = ApiClient().dio;

  Future<CashShiftPage> getSummary({int page = 1, int pageSize = 10}) async {
    final response = await _dio.get(
      '/cash-shifts',
      queryParameters: {
        'page': page < 1 ? 1 : page,
        'pageSize': pageSize.clamp(1, 50).toInt(),
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return CashShiftPage.fromJson(data);
    return const CashShiftPage(
      currentShift: null,
      shifts: [],
      page: 1,
      pageSize: 10,
      total: 0,
      totalPages: 1,
    );
  }

  Future<CashTransactionPage> getTransactions(
    String shiftId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _dio.get(
      '/cash-shifts/$shiftId/transactions',
      queryParameters: {
        'page': page < 1 ? 1 : page,
        'pageSize': pageSize.clamp(1, 50).toInt(),
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return CashTransactionPage.fromJson(data);
    return CashTransactionPage(
      items: const [],
      page: page,
      pageSize: pageSize,
      total: 0,
      totalPages: 1,
    );
  }

  Future<void> openShift({
    required String openingCash,
    String? handoffExplanation,
  }) async {
    await _dio.post('/cash-shifts', data: {
      'openingCash': openingCash,
      if (handoffExplanation != null && handoffExplanation.trim().isNotEmpty)
        'handoffExplanation': handoffExplanation.trim(),
    });
  }

  Future<void> recordTransaction({
    required String shiftId,
    required String transactionType,
    required String category,
    required String amount,
    String? notes,
  }) async {
    await _dio.post('/cash-shifts/$shiftId/transactions', data: {
      'transactionType': transactionType,
      'category': category,
      'amount': amount,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    });
  }

  Future<Map<String, dynamic>> previewClose({
    required String shiftId,
    required String actualCash,
  }) async {
    final response = await _dio.post(
      '/cash-shifts/$shiftId/close/preview',
      data: {'actualCash': actualCash},
    );
    final data = response.data;
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<void> closeShift({
    required String shiftId,
    required String actualCash,
    String? explanation,
  }) async {
    await _dio.post('/cash-shifts/$shiftId/close', data: {
      'actualCash': actualCash,
      if (explanation != null && explanation.trim().isNotEmpty)
        'explanation': explanation.trim(),
    });
  }

  String messageOf(Object error) {
    if (error is DioException && error.response?.data is Map<String, dynamic>) {
      final body = error.response!.data as Map<String, dynamic>;
      final message = body['error']?.toString();
      if (message != null && message.isNotEmpty) return message;
    }
    return 'Không kết nối được máy chủ. Kiểm tra mạng và thử lại.';
  }
}
