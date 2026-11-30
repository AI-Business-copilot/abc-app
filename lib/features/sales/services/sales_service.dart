import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/services/commerce_service.dart';

class SalesService extends CommerceService {
  SalesService({super.dio});
  Future<CommercePage> orders(Json query) => page('/sales/orders', query);
  Future<Json> order(String id) => read('/sales/orders/$id');
  Future<Json> create(Json payload) => write('/sales/orders', payload);
  Future<Json> preview(List<Json> items) =>
      write('/sales/orders/promotion-preview', {'items': items});
  Future<Json> pay(
    Json order, {
    required String method,
    String reference = '',
  }) => write('/sales/orders/${order['id']}/payments', {
    'confirmed': true,
    'paymentMethod': method,
    'amount': order['totalNetAmount'],
    if (reference.trim().isNotEmpty) 'paymentReference': reference.trim(),
  });
  Future<Json> cancel(String id) => write('/sales/orders/$id/cancel');
  Future<CommercePage> customers(Json query) => page('/sales/customers', query);
  Future<Json> createCustomer(String name, String phone) =>
      write('/sales/customers', {'name': name.trim(), 'phone': phone.trim()});
}
