import 'package:dio/dio.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/network/api_client.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import 'package:abc_app/features/invoices/models/invoice_models.dart';
import 'package:abc_app/features/invoices/services/invoice_service.dart';
import '../models/customer_insights.dart';
import '../models/customer_model.dart';
import '../models/management_return.dart';
import 'management_returns_service.dart';

/// Tải và gộp dữ liệu bán/trả để hiển thị danh sách và chi tiết khách hàng.
/// Mobile chủ động tải từng trang (tối đa 10 trang × 100 dòng) vì API
/// /sales/orders không trả tổng hợp theo customerId.
class CustomerInsightsService {
  final _invoiceService = InvoiceService();
  final _returnsService = ManagementReturnsService();
  final _dio = ApiClient().dio;
  final _day = DateFormat('yyyy-MM-dd');

  /// Ho so khach hang da co ma/dia chi/ghi chu/anh dai dien (backend luu cac truong nay).
  Future<CustomerItem?> loadProfile(String customerId) async {
    if (customerId.isEmpty) return null;
    try {
      final response = await _dio.get('/sales/customers/$customerId');
      final data = response.data;
      if (data is Map<String, dynamic>) return CustomerItem.fromJson(data);
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Cong no do backend tinh tu don va phieu thu. Tra null de detail tu tinh khi API loi.
  Future<List<CustomerDebt>?> loadDebts(String customerId, InvoiceDateRange range) async {
    if (customerId.isEmpty) return null;
    try {
      final response = await _dio.get(
        '/sales/customers/$customerId/debt',
        queryParameters: {
          if (range.from != null) 'from': _day.format(range.from!),
          if (range.to != null) 'to': _day.format(range.to!),
        },
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['items'] is List) {
        return (data['items'] as List)
            .whereType<Map<String, dynamic>>()
            .map(CustomerDebt.fromJson)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<InvoiceOrder>> loadOrders({
    required InvoiceDateRange range,
    String? phone,
    int maxPages = 10,
  }) async {
    final all = <InvoiceOrder>[];
    for (var page = 1; page <= maxPages; page++) {
      final result = await _invoiceService.getInvoices(
        search: phone,
        from: range.from,
        to: range.to,
        sort: InvoiceSort.newest,
        page: page,
        pageSize: 100,
      );
      all.addAll(result.items);
      if (!result.hasMore) break;
    }
    return all;
  }

  Future<List<ManagementReturn>> loadReturns({
    required InvoiceDateRange range,
    String? customerId,
    int maxPages = 10,
  }) async {
    final all = await _returnsService.getAll(maxPages: maxPages);
    return all.where((item) {
      if (!range.containsDate(DateTime.tryParse(item.createdAt) ?? DateTime.fromMillisecondsSinceEpoch(0))) {
        return false;
      }
      if (customerId != null && item.customerId != customerId) return false;
      return item.isCompleted;
    }).toList();
  }

  /// Lịch sử giao dịch của 1 khách hàng, gồm hóa đơn và phiếu trả có liên quan.
  List<CustomerTransaction> buildHistory({
    required String customerId,
    required String phone,
    required InvoiceDateRange range,
    required List<InvoiceOrder> orders,
    required List<ManagementReturn> returns,
  }) {
    final result = <CustomerTransaction>[];
    for (final order in orders) {
      if (order.customerId != customerId) continue;
      if (!range.containsDate(
          DateTime.tryParse(order.createdAt) ?? DateTime.fromMillisecondsSinceEpoch(0))) {
        continue;
      }
      result.add(CustomerTransaction.fromOrder(order));
    }
    for (final item in returns) {
      if (item.customerId != customerId) continue;
      result.add(CustomerTransaction.fromReturn(item));
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  String messageOf(Object error) {
    if (error is DioException && error.response?.data is Map<String, dynamic>) {
      final message = (error.response!.data as Map<String, dynamic>)['error']?.toString();
      if (message != null && message.isNotEmpty) return message;
    }
    return 'Không tải được dữ liệu hóa đơn. Kiểm tra kết nối máy chủ.';
  }
}
