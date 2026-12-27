import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/services/commerce_service.dart';

class SalesService extends CommerceService {
  SalesService({super.dio});
  @override
  Future<Json> variants(String search, {String categoryId = ''}) =>
      read('/inventory/variants', {
        'search': search,
        'categoryId': categoryId,
        'limit': 60,
        'pricedOnly': true,
      });
  Future<CommercePage> orders(Json query) =>
      page('/sales/orders', {...query, 'compact': true});
  Future<Json> order(String id) =>
      read('/sales/orders/$id', {'includeLedger': false});
  Future<Json> create(Json payload) => write('/sales/orders', payload);
  Future<Json> preview(List<Json> items) =>
      write('/sales/orders/promotion-preview', {'items': items});
  Future<Json> pay(
    Json order, {
    required String method,
    String reference = '',
    String? cashReceived,
  }) {
    if (method != 'CASH') {
      throw ArgumentError(
        'Chuyển khoản phải được hệ thống đối soát qua mã QR.',
      );
    }
    return write('/sales/orders/${order['id']}/payments', {
      'confirmed': true,
      'paymentMethod': method,
      'amount': order['totalNetAmount'],
      if (reference.trim().isNotEmpty) 'paymentReference': reference.trim(),
      if (method == 'CASH' && cashReceived != null)
        'cashReceived': cashReceived,
    });
  }

  Future<Json> bankTransfer(String id, {bool check = false}) =>
      write('/sales/orders/$id/bank-transfer${check ? '/check' : ''}');
  Future<Json> cancel(String id) => write('/sales/orders/$id/cancel');
  Future<CommercePage> customers(Json query) => page('/sales/customers', query);
  Future<Json> createCustomer(String name, String phone) =>
      write('/sales/customers', {'name': name.trim(), 'phone': phone.trim()});
}
