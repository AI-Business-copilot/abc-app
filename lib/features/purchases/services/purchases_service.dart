import 'dart:convert';
import 'dart:typed_data';

import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/services/commerce_service.dart';
import 'package:dio/dio.dart';

class PurchasesService extends CommerceService {
  PurchasesService({super.dio});
  Future<CommercePage> suppliers(Json query) =>
      page('/purchases/suppliers', query);
  Future<Json> saveSupplier(Json payload, {String? id}) => write(
    id == null ? '/purchases/suppliers' : '/purchases/suppliers/$id',
    payload,
    id == null ? 'POST' : 'PATCH',
  );
  Future<Json> lookupTax(String code) =>
      read('/purchases/suppliers/tax-lookup', {'taxCode': code});
  Future<CommercePage> products(String id, Json query) =>
      page('/purchases/suppliers/$id/products', query);
  Future<Json> saveProduct(String id, Json payload) =>
      write('/purchases/suppliers/$id/products', payload, 'PUT');
  Future<Json> retireProduct(String id, String variantId) =>
      write('/purchases/suppliers/$id/products/$variantId', null, 'DELETE');
  Future<Json> importProducts(
    String id,
    String filename,
    Uint8List bytes, {
    Json? mapping,
    String? digest,
  }) => write(
    '/purchases/suppliers/$id/products/import/${digest == null ? 'preview' : 'confirm'}',
    FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      if (mapping != null) 'mapping': jsonEncode(mapping),
      'digest': ?digest,
    }),
  );
  Future<Json> reconciliation(String id) =>
      read('/purchases/suppliers/$id/debt-reconciliation');
  Future<Json> applyReconciliation(Json preview) => write(
    '/purchases/suppliers/${preview['supplierId']}/debt-reconciliation',
    {'apply': true, 'expectedDebtAmount': preview['storedDebtAmount']},
  );
  Future<CommercePage> orders(Json query) => page('/purchases/orders', query);
  Future<Json> order(String id) => read('/purchases/orders/$id');
  Future<Json> saveOrder(Json payload, {String? id}) => write(
    id == null ? '/purchases/orders' : '/purchases/orders/$id',
    payload,
    id == null ? 'POST' : 'PATCH',
  );
  Future<Json> orderAction(String id, String action) {
    if (!['confirm', 'cancel', 'close'].contains(action)) {
      throw ArgumentError.value(action);
    }
    return write('/purchases/orders/$id/$action');
  }

  Future<Json> receive(String id, Json payload) =>
      write('/purchases/orders/$id/receipts', payload);
  Future<Json> previewReceipt(String id, Json payload) =>
      write('/purchases/orders/$id/receipt-drafts', payload);
  Future<Json> confirmReceipt(String id, String token) => write(
    '/purchases/orders/$id/receipt-drafts/confirm',
    {'draftToken': token},
  );
  Future<CommercePage> receipts(Json query) =>
      page('/purchases/receipts', query);
  Future<Json> receipt(String id) => read('/purchases/receipts/$id');
  Future<Json> pay(String id, String cumulativeTotal) => write(
    '/purchases/receipts/$id/payment',
    {'paidAmount': cumulativeTotal},
    'PATCH',
  );
  Future<Json> payments(String id) => read('/purchases/receipts/$id/payments');
  Future<Json> correct(Json receipt, List<Json> items) => write(
    '/purchases/receipts/${receipt['id']}/items',
    {'expectedTotalAmount': receipt['totalAmount'], 'items': items},
    'PATCH',
  );
}
