import 'package:dio/dio.dart';
import 'package:abc_app/core/network/api_client.dart';
import '../models/management_return.dart';

/// Đọc danh sách phiếu trả hàng phục vụ lịch sử khách hàng và báo cáo.
/// Backend không có bộ lọc ngày trên endpoint này nên mobile lọc theo
/// `createdAt` sau khi tải.
class ManagementReturnsService {
  final _dio = ApiClient().dio;

  Future<List<ManagementReturn>> getAll({int maxPages = 10}) async {
    final all = <ManagementReturn>[];
    for (var page = 1; page <= maxPages; page++) {
      final response = await _dio.get(
        '/customer-returns',
        queryParameters: {'page': page, 'pageSize': 100},
      );
      final data = response.data;
      if (data is! Map<String, dynamic>) break;
      final rawItems = data['items'] is List ? data['items'] as List : const [];
      all.addAll(rawItems
          .whereType<Map<String, dynamic>>()
          .map(ManagementReturn.fromJson));
      final pagination = data['pagination'] is Map<String, dynamic>
          ? data['pagination'] as Map<String, dynamic>
          : const <String, dynamic>{};
      final totalPages = (pagination['totalPages'] as num?)?.toInt() ?? 1;
      if (page >= totalPages) break;
    }
    return all;
  }

  String messageOf(Object error) {
    if (error is DioException && error.response?.data is Map<String, dynamic>) {
      final message = (error.response!.data as Map<String, dynamic>)['error']?.toString();
      if (message != null && message.isNotEmpty) return message;
    }
    return 'Không tải được phiếu trả hàng. Kiểm tra kết nối máy chủ.';
  }
}
