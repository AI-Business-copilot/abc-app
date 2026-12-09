import 'dart:io';

import 'package:dio/dio.dart';
import 'package:abc_app/core/network/api_client.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';

/// Creates a scrap order with its evidence photos.
///
/// The endpoint is `multipart/form-data`: the photos go into the `files` field and the
/// order fields are sent as text parts. The `Content-Type: application/json` base header
/// of [ApiClient] must not reach this request, otherwise Dio would not add the multipart
/// boundary and the server would reject the body.
class ScrapUploadService {
  final _dio = ApiClient().dio;

  Future<ScrapOrder> createScrapOrder({
    required String lotItemId,
    required ScrapCauseCode causeCode,
    required DisposalMethod disposalMethod,
    required String disposalLocation,
    /// The code of the lot label the staff scanned. The server checks that it points at the lot
    /// item of the order.
    String? scannedBarcode,
    ScrapScope? scope,
    int? quantity,
    String? causeDetail,
    required List<File> images,
  }) async {
    final form = FormData();
    form.fields.add(MapEntry('lotItemId', lotItemId));
    // The server writes the plain-text reason from the cause code, so staff never state it.
    form.fields.add(MapEntry('causeCode', causeCode.code));
    form.fields.add(MapEntry('disposalMethod', disposalMethod.code));
    form.fields.add(MapEntry('disposalLocation', disposalLocation.trim()));
    if (quantity != null) form.fields.add(MapEntry('quantity', quantity.toString()));
    if (causeDetail != null && causeDetail.trim().isNotEmpty) {
      form.fields.add(MapEntry('causeDetail', causeDetail.trim()));
    }
    // No quantity is sent: the order always covers the whole stock of the lot item, and the
    // server reads the balance to know how much that is.
    if (scannedBarcode != null && scannedBarcode.trim().isNotEmpty) {
      form.fields.add(MapEntry('scannedBarcode', scannedBarcode.trim()));
    }
    for (final file in images) {
      form.files.add(
        MapEntry(
          'files',
          await MultipartFile.fromFile(file.path),
        ),
      );
    }

    final response = await _dio.post(
      '/inventory/scrap-orders',
      data: form,
      options: Options(
        contentType: 'multipart/form-data',
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 60),
      ),
    );

    return ScrapOrder.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }
}
