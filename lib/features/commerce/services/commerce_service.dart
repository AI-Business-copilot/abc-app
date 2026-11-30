import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';

class CommerceService {
  CommerceService({Dio? dio}) : dio = dio ?? ApiClient().dio;
  final Dio dio;
  Future<Json> read(String path, [Json query = const {}]) async =>
      object((await dio.get(path, queryParameters: query)).data);
  Future<Json> write(
    String path, [
    Object? body,
    String method = 'POST',
  ]) async => object(
    (await dio.request(
      path,
      data: body ?? <String, dynamic>{},
      options: Options(method: method),
    )).data,
  );
  Future<CommercePage> page(String path, Json query) async =>
      CommercePage.fromJson(await read(path, query));
  Future<Json?> shift(String domain) async {
    final data = (await dio.get('/$domain/cash-shifts/current')).data;
    return data == null ? null : object(data);
  }

  Future<Json> openShift(String domain, String opening) => write(
    '/$domain/cash-shifts',
    {'openingCash': Money.parse(opening).toString()},
  );
  Future<Json> variants(String search, {String categoryId = ''}) => read(
    '/inventory/variants',
    {'search': search, 'categoryId': categoryId, 'limit': 100},
  );
  Future<Json> lots(String id) => read('/inventory/lots', {'variantId': id});
}
