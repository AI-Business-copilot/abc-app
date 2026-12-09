import 'package:abc_app/core/network/api_client.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';

/// Thin Dio wrapper around the F08 scrap order endpoints (JSON only).
/// The multipart create call lives in `scrap_upload_service.dart`.
class ScrapService {
  final _dio = ApiClient().dio;

  /// `GET /inventory/scrap-orders`
  Future<({List<ScrapOrder> orders, int total})> listScrapOrders({
    ScrapStatus? status,
    int skip = 0,
    int take = 50,
  }) async {
    final response = await _dio.get(
      '/inventory/scrap-orders',
      queryParameters: {
        if (status != null) 'status': status.code,
        'skip': skip,
        'take': take,
      },
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final orders = (data['orders'] as List?) ?? const [];
    return (
      orders: orders
          .whereType<Map<String, dynamic>>()
          .map(ScrapOrder.fromJson)
          .toList(),
      total: (data['total'] as num?)?.toInt() ?? 0,
    );
  }

  /// `GET /inventory/scrap-orders/:id` — the order with its signed evidence photos.
  Future<ScrapOrderDetail> getScrapOrder(String id) async {
    final response = await _dio.get('/inventory/scrap-orders/$id');
    return ScrapOrderDetail.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
  }

  /// `GET /inventory/scrap-orders/:id/images` — the photos alone, with 5-minute signed URLs.
  Future<List<ScrapImage>> listScrapImages(String id) async {
    final response = await _dio.get('/inventory/scrap-orders/$id/images');
    final data = response.data;
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map(ScrapImage.fromJson)
          .toList();
    }
    return const [];
  }

  /// `PATCH /inventory/scrap-orders/:id` — only the creator can change a pending order.
  ///
  /// The server writes the plain-text reason from the cause code, so the reason is never sent.
  /// Quantities are fixed at creation for both whole-lot and partial orders.
  Future<ScrapOrder> updateScrapOrder(
    String id, {
    ScrapCauseCode? causeCode,
    String? causeDetail,
  }) async {
    final response = await _dio.patch(
      '/inventory/scrap-orders/$id',
      data: {
        if (causeCode != null) 'causeCode': causeCode.code,
        if (causeDetail != null) 'causeDetail': causeDetail.trim(),
      },
    );
    return ScrapOrder.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `PATCH /inventory/scrap-orders/:id/dossier` — records the disposal dossier.
  ///
  /// Every field is optional, so the dossier can be filled in over several steps.
  Future<ScrapOrder> recordScrapDossier(
    String id, {
    ScrapCauseCode? causeCode,
    DisposalMethod? disposalMethod,
    String? disposalLocation,
    DateTime? disposalDate,
    double? compensatedAmount,
    String? witnessNames,
    /// The provision already set aside for this loss.
    double? provisionAmount,
  }) async {
    final response = await _dio.patch(
      '/inventory/scrap-orders/$id/dossier',
      data: {
        if (causeCode != null) 'causeCode': causeCode.code,
        if (disposalMethod != null) 'disposalMethod': disposalMethod.code,
        if (disposalLocation != null) 'disposalLocation': disposalLocation.trim(),
        if (disposalDate != null) 'disposalDate': disposalDate.toIso8601String(),
        if (compensatedAmount != null) 'compensatedAmount': compensatedAmount,
        if (witnessNames != null && witnessNames.trim().isNotEmpty)
          'witnessNames': witnessNames.trim(),
        if (provisionAmount != null) 'provisionAmount': provisionAmount,
      },
    );
    return ScrapOrder.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `PATCH /inventory/scrap-orders/:id/confirm-disposal` — owner only, on an approved order.
  ///
  /// It records the day the goods were physically destroyed. The day defaults to today.
  Future<ScrapOrder> confirmScrapDisposal(String id, {DateTime? disposalDate}) async {
    final response = await _dio.patch(
      '/inventory/scrap-orders/$id/confirm-disposal',
      data: {
        if (disposalDate != null) 'disposalDate': disposalDate.toIso8601String(),
      },
    );
    return ScrapOrder.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `GET /inventory/scrap-orders/:id/dossier-report` — the tax dossier as the server builds it.
  Future<DisposalDossierReport> getScrapDossierReport(String id) async {
    final response = await _dio.get('/inventory/scrap-orders/$id/dossier-report');
    return DisposalDossierReport.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
  }

  /// `DELETE /inventory/scrap-orders/:id` — only the creator can delete a pending order.
  Future<void> deleteScrapOrder(String id) async {
    await _dio.delete('/inventory/scrap-orders/$id');
  }

  /// `PATCH /inventory/scrap-orders/:id/approve` — owner only.
  /// The ids must match the photos currently on the order, otherwise the server answers 409.
  Future<ApproveScrapResult> approveScrapOrder(String id, List<String> reviewedImageIds) async {
    final response = await _dio.patch(
      '/inventory/scrap-orders/$id/approve',
      data: {'reviewedImageIds': reviewedImageIds},
    );
    return ApproveScrapResult.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
  }

  /// `PATCH /inventory/scrap-orders/:id/reject` — owner only.
  Future<ScrapOrder> rejectScrapOrder(
    String id, {
    required RejectionReasonCode reasonCode,
    String? note,
  }) async {
    final response = await _dio.patch(
      '/inventory/scrap-orders/$id/reject',
      data: {
        'reasonCode': reasonCode.code,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return ScrapOrder.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `PATCH /inventory/scrap-orders/:id/cancel` — owner only, closes without a decision.
  Future<ScrapOrder> cancelScrapOrder(String id, {String? note}) async {
    final response = await _dio.patch(
      '/inventory/scrap-orders/$id/cancel',
      data: {if (note != null && note.trim().isNotEmpty) 'note': note.trim()},
    );
    return ScrapOrder.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `GET /inventory/scrap-statistics`
  Future<ScrapStatistics> getStatistics() async {
    final response = await _dio.get('/inventory/scrap-statistics');
    return ScrapStatistics.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
  }
}
