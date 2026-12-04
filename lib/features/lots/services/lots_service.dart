import 'package:dio/dio.dart';
import 'package:abc_app/core/network/api_client.dart';
// The lot label lookup is shared with F07, so the scanned lot item comes from the same model.
// `ShelfCellLocation` is hidden here: the lot models define their own one.
import 'package:abc_app/features/audits/models/audit_models.dart' hide ShelfCellLocation;
// The shelf models live with the audit scope: F07 picks a shelf position the same way.
import 'package:abc_app/features/audits/models/audit_scope_models.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';

/// Thin Dio wrapper around the F08 lot endpoints.
class LotsService {
  final _dio = ApiClient().dio;

  /// `GET /inventory/lots/expiring` — flat list of lot items.
  Future<ExpiringLotsResult> getExpiringLots({
    LotStatus? status,
    int skip = 0,
    int take = 50,
    String? shelfCellId,
  }) async {
    final response = await _dio.get(
      '/inventory/lots/expiring',
      queryParameters: {
        if (status != null) 'status': status.code,
        'shelfCellId': ?shelfCellId,
        'skip': skip,
        'take': take,
      },
    );
    return ExpiringLotsResult.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
  }

  /// `GET /inventory/lots/expiring?groupBy=lot` — one row per batch.
  Future<ExpiringLotsResult> getExpiringBatches({
    LotStatus? status,
    int skip = 0,
    int take = 50,
    String? shelfCellId,
  }) async {
    final response = await _dio.get(
      '/inventory/lots/expiring',
      queryParameters: {
        if (status != null) 'status': status.code,
        'shelfCellId': ?shelfCellId,
        'groupBy': 'lot',
        'skip': skip,
        'take': take,
      },
    );
    return ExpiringLotsResult.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
  }

  /// `GET /inventory/lots/expiring?groupBy=product` — the product > SKU > lot tree.
  Future<ExpiringLotsResult> getExpiringProducts({
    LotStatus? status,
    int skip = 0,
    int take = 50,
    String? shelfCellId,
  }) async {
    final response = await _dio.get(
      '/inventory/lots/expiring',
      queryParameters: {
        if (status != null) 'status': status.code,
        'shelfCellId': ?shelfCellId,
        'groupBy': 'product',
        'skip': skip,
        'take': take,
      },
    );
    return ExpiringLotsResult.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
  }

  /// `PATCH /inventory/lots/:lotId/items/:itemId/scrap-task` — the Owner hands a lot over to
  /// one employee, who then files the scrap order. The photos have to come from the person in
  /// front of the goods, so the Owner never files the order himself.
  Future<ScrapTask?> assignScrapTask(
    String lotId,
    String lotItemId,
    String assignedToUserId,
  ) async {
    final response = await _dio.patch(
      '/inventory/lots/$lotId/items/$lotItemId/scrap-task',
      data: {'assignedToUserId': assignedToUserId},
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    return data.isEmpty ? null : ScrapTask.fromJson(data);
  }

  /// `DELETE /inventory/lots/:lotId/items/:itemId/scrap-task` — the Owner takes the task back,
  /// so any employee may file the order again.
  Future<void> unassignScrapTask(String lotId, String lotItemId) async {
    await _dio.delete('/inventory/lots/$lotId/items/$lotItemId/scrap-task');
  }

  /// `GET /inventory/lots/:id` — one batch with its variant items.
  Future<LotBatch> getLot(String lotId) async {
    final response = await _dio.get('/inventory/lots/$lotId');
    return LotBatch.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `GET /inventory/shelves` — every shelf of the shop, with the positions it holds.
  ///
  /// The shelf models live with the audit scope, because F07 picks a shelf position the same way.
  Future<List<Shelf>> getShelves() async {
    final response = await _dio.get('/inventory/shelves');
    final data = response.data as List? ?? const [];
    return data.whereType<Map<String, dynamic>>().map(Shelf.fromJson).toList();
  }

  /// `PATCH /inventory/lots/:lotId/items/:itemId/shelf` — puts a lot item on a shelf.
  ///
  /// The position is created when it does not exist yet, so the caller only names the shelf, the
  /// level and the slot.
  Future<ShelfCellLocation?> assignLotItemShelf(
    String lotId,
    String lotItemId, {
    required String shelfId,
    required int level,
    required int slot,
  }) async {
    final response = await _dio.patch(
      '/inventory/lots/$lotId/items/$lotItemId/shelf',
      data: {
        'shelfId': shelfId,
        'level': level,
        'slot': slot,
      },
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final cell = data['shelfCell'];
    return cell is Map<String, dynamic> ? ShelfCellLocation.fromJson(cell) : null;
  }

  /// `GET /inventory/lot-items/barcode/:barcode` — the lot item a scanned label points at.
  ///
  /// Returns null when the backend answers 404, which means the code belongs to no lot item of
  /// this shop. Any other failure is left to the caller, so the real error is shown.
  Future<ScannedLotItem?> findLotItemByBarcode(String barcode) async {
    final code = barcode.trim();
    if (code.isEmpty) return null;

    try {
      final response = await _dio.get('/inventory/lot-items/barcode/$code');
      final data = (response.data as Map<String, dynamic>?) ?? const {};
      return ScannedLotItem.fromJson(data);
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return null;
      rethrow;
    }
  }
}
