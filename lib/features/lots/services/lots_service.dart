import 'package:abc_app/core/network/api_client.dart';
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

  /// `GET /inventory/lots/:id` — one batch with its variant items.
  Future<LotBatch> getLot(String lotId) async {
    final response = await _dio.get('/inventory/lots/$lotId');
    return LotBatch.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `POST /inventory/lots/:lotId/items/:itemId/quarantine` — pulls a quantity off the shelf.
  Future<void> quarantineLot(
    String lotId,
    String lotItemId, {
    required int quantity,
    String? note,
  }) async {
    await _dio.post(
      '/inventory/lots/$lotId/items/$lotItemId/quarantine',
      data: {
        'quantity': quantity,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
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

  /// `GET /inventory/variants/:variantId/quarantine` — the variant-level quarantine of a SKU,
  /// or null when the SKU is not quarantined.
  Future<VariantQuarantine?> getVariantQuarantine(String variantId) async {
    final response = await _dio.get('/inventory/variants/$variantId/quarantine');
    final data = response.data;
    if (data is Map<String, dynamic> && data.isNotEmpty) {
      return VariantQuarantine.fromJson(data);
    }
    return null;
  }

  /// `POST /inventory/variants/:variantId/quarantine` — pulls a quantity of a product that has
  /// no lot item off the shelf.
  Future<void> quarantineVariant(
    String variantId, {
    required int quantity,
    String? note,
  }) async {
    await _dio.post(
      '/inventory/variants/$variantId/quarantine',
      data: {
        'quantity': quantity,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
  }
}
