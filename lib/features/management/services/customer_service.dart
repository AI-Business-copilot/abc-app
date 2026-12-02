import 'package:dio/dio.dart';
import 'package:abc_app/core/network/api_client.dart';
import '../models/customer_model.dart';

class CustomerService {
  final _dio = ApiClient().dio;

  Future<CustomerPage> getCustomers({
    String? search,
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _dio.get(
      '/sales/customers',
      queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        'page': page,
        'pageSize': pageSize,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return CustomerPage.fromJson(data);
    return CustomerPage(
      items: const [],
      page: page,
      pageSize: pageSize,
      total: 0,
      totalPages: 1,
    );
  }

  Future<CustomerItem> createCustomer({
    required String name,
    required String phone,
  }) async {
    final response = await _dio.post(
      '/sales/customers',
      data: {
        'name': name.trim(),
        'phone': phone.trim(),
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return CustomerItem.fromJson(data);
    throw const FormatException('Không đọc được khách hàng vừa tạo.');
  }

  String messageOf(Object error) {
    if (error is DioException && error.response?.data is Map<String, dynamic>) {
      final body = error.response!.data as Map<String, dynamic>;
      final message = body['error']?.toString();
      if (message != null && message.isNotEmpty) return message;
    }
    if (error.toString().contains('409')) return 'Số điện thoại khách hàng đã tồn tại.';
    return 'Không kết nối được máy chủ. Kiểm tra mạng và thử lại.';
  }
}
