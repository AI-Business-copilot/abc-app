import 'package:dio/dio.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/network/api_client.dart';
import '../models/purchase_models.dart';
import '../models/purchase_receipt_models.dart';

/// API mua hàng: /purchases/... qua ApiClient (baseUrl đã có /api).
/// Backend áp dụng requireSupabaseIdentity → requireBusinessScope →
/// inventory.read + finance.read; ghi cần thêm inventory.receive.
class PurchasesService {
  final _dio = ApiClient().dio;

  Future<List<Supplier>> getSuppliers({String? search}) async {
    final response = await _dio.get(
      '/purchases/suppliers',
      queryParameters: {
        'isActive': 'true',
        'pageSize': 100,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) {
      final items = data['items'] is List ? data['items'] as List : const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map((e) => Supplier.fromJson(e))
          .toList();
    }
    return const [];
  }

  /// Danh mục SKU đang cung cấp — backend chỉ nhận các SKU này khi tạo PO.
  Future<List<SupplierProduct>> getSupplierProducts(
    String supplierId, {
    String? search,
  }) async {
    final response = await _dio.get(
      '/purchases/suppliers/$supplierId/products',
      queryParameters: {
        'kind': 'catalog',
        'isActive': 'true',
        'pageSize': 100,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) {
      final items = data['items'] is List ? data['items'] as List : const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map((e) => SupplierProduct.fromJson(e))
          .toList();
    }
    return const [];
  }

  Future<PurchaseOrderPage> getOrders({
    String? search,
    String? status,
    DateTime? from,
    DateTime? to,
    int page = 1,
    int pageSize = 20,
  }) async {
    final day = DateFormat('yyyy-MM-dd');
    final response = await _dio.get(
      '/purchases/orders',
      queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (status != null && status.isNotEmpty) 'status': status,
        if (from != null) 'from': day.format(from),
        if (to != null) 'to': day.format(to),
        'page': page,
        'pageSize': pageSize,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return PurchaseOrderPage.fromJson(data);
    return PurchaseOrderPage(
      items: const [],
      page: page,
      pageSize: pageSize,
      total: 0,
      totalPages: 1,
    );
  }

  Future<PurchaseOrder> getOrder(String id) async {
    final response = await _dio.get('/purchases/orders/$id');
    final data = response.data;
    if (data is Map<String, dynamic>) return PurchaseOrder.fromJson(data);
    throw const FormatException('Phản hồi đơn đặt hàng không hợp lệ.');
  }

  /// Tạo PO. Không gửi orderDate để backend tự lấy ngày Việt Nam,
  /// tránh lệch múi giờ khi thiết bị ở múi khác.
  Future<PurchaseOrder> createOrder({
    required String code,
    required String supplierId,
    required DateTime expectedDeliveryDate,
    required List<Map<String, dynamic>> items,
  }) async {
    final response = await _dio.post(
      '/purchases/orders',
      data: {
        'poCode': code.trim(),
        'supplierId': supplierId,
        'expectedDeliveryDate': DateFormat('yyyy-MM-dd').format(expectedDeliveryDate),
        'items': items,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return PurchaseOrder.fromJson(data);
    throw const FormatException('Không đọc được đơn đặt hàng vừa tạo.');
  }

  /// Danh sách phiếu nhập. Backend lọc theo receivedAt và hỗ trợ tìm theo
  /// mã phiếu, tên NCC, mã PO hoặc SKU — không có tham số sort/summary.
  Future<PurchaseReceiptPage> getReceipts({
    String? search,
    String? status,
    String? supplierId,
    String? poId,
    DateTime? from,
    DateTime? to,
    int page = 1,
    int pageSize = 100,
  }) async {
    final day = DateFormat('yyyy-MM-dd');
    final response = await _dio.get(
      '/purchases/receipts',
      queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (status != null && status.isNotEmpty) 'status': status,
        if (supplierId != null && supplierId.isNotEmpty) 'supplierId': supplierId,
        if (poId != null && poId.isNotEmpty) 'poId': poId,
        if (from != null) 'from': day.format(from),
        if (to != null) 'to': day.format(to),
        'page': page,
        'pageSize': pageSize,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return PurchaseReceiptPage.fromJson(data);
    return PurchaseReceiptPage(
      items: const [],
      page: page,
      pageSize: pageSize,
      total: 0,
      totalPages: 1,
    );
  }

  Future<PurchaseReceipt> getReceipt(String id) async {
    final response = await _dio.get('/purchases/receipts/$id');
    final data = response.data;
    if (data is Map<String, dynamic>) return PurchaseReceipt.fromJson(data);
    throw const FormatException('Phản hồi phiếu nhập không hợp lệ.');
  }

  /// Nhận hàng vào đơn đặt hàng hiện có. `paidAmount` là chuỗi decimal.
  Future<PurchaseReceipt> createReceipt({
    required String orderId,
    required String code,
    required String paidAmount,
    required List<Map<String, dynamic>> items,
  }) async {
    final response = await _dio.post(
      '/purchases/orders/$orderId/receipts',
      data: {
        'receiptCode': code.trim(),
        'paidAmount': paidAmount,
        'items': items,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return PurchaseReceipt.fromJson(data);
    throw const FormatException('Không đọc được phiếu nhập vừa tạo.');
  }

  /// Tạo NCC ngay trong luồng lập phiếu. Trả về NCC đã được backend lưu.
  Future<Supplier> createSupplier({
    required String name,
    String? code,
    String? phone,
    String? contactPerson,
    String? email,
    String? address,
    String? taxCode,
  }) async {
    final response = await _dio.post(
      '/purchases/suppliers',
      data: {
        'name': name.trim(),
        if (code != null && code.trim().isNotEmpty) 'supplierCode': code.trim().toUpperCase(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (contactPerson != null && contactPerson.trim().isNotEmpty) 'contactPerson': contactPerson.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
        if (taxCode != null && taxCode.trim().isNotEmpty) 'taxCode': taxCode.trim(),
        'isActive': true,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return Supplier.fromJson(data);
    throw const FormatException('Không đọc được nhà cung cấp vừa tạo.');
  }

  /// Đưa một SKU vào danh mục cung ứng của NCC để có thể đặt mua ngay.
  Future<void> saveSupplierProduct({
    required String supplierId,
    required String variantId,
    required String supplyPrice,
    String? supplierSku,
    String? supplierProductName,
    int minOrderQty = 1,
    int orderMultiple = 1,
    int leadTimeDays = 0,
  }) async {
    await _dio.put(
      '/purchases/suppliers/$supplierId/products',
      data: {
        'variantId': variantId,
        'supplyPrice': supplyPrice,
        'supplierSku': supplierSku ?? '',
        'supplierProductName': supplierProductName ?? '',
        'minOrderQty': minOrderQty,
        'orderMultiple': orderMultiple,
        'leadTimeDays': leadTimeDays,
        'isActive': true,
      },
    );
  }

  /// Thông báo lỗi ưu tiên lấy field "error" từ response backend.
  String messageOf(Object error) {
    if (error is DioException && error.response?.data is Map<String, dynamic>) {
      final body = error.response!.data as Map<String, dynamic>;
      final message = body['error']?.toString();
      if (message != null && message.isNotEmpty) return message;
    }
    return purchaseErrorMessage(error);
  }
}
