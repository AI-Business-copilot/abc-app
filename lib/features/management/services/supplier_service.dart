import 'package:dio/dio.dart';
import 'package:abc_app/core/network/api_client.dart';
import '../models/supplier_model.dart';

class SupplierService {
  final _dio = ApiClient().dio;

  Future<SupplierPage> getSuppliers({
    String? search,
    bool? isActive,
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _dio.get(
      '/purchases/suppliers',
      queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (isActive != null) 'isActive': isActive.toString(),
        'page': page,
        'pageSize': pageSize,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return SupplierPage.fromJson(data);
    return SupplierPage(items: const [], page: page, pageSize: pageSize, total: 0, totalPages: 1);
  }

  Future<SupplierItem> createSupplier(Map<String, dynamic> data) async {
    final response = await _dio.post('/purchases/suppliers', data: data);
    final body = response.data;
    if (body is Map<String, dynamic>) return SupplierItem.fromJson(body);
    throw const FormatException('Không đọc được nhà cung cấp vừa tạo.');
  }

  Future<SupplierItem> updateSupplier(String id, Map<String, dynamic> data) async {
    final response = await _dio.patch('/purchases/suppliers/$id', data: data);
    final body = response.data;
    if (body is Map<String, dynamic>) return SupplierItem.fromJson(body);
    throw const FormatException('Không đọc được nhà cung cấp vừa cập nhật.');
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
