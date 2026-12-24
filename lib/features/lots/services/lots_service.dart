import 'package:dio/dio.dart';
import 'package:abc_app/features/lots/models/lot_handling.dart';
import 'package:abc_app/core/network/api_client.dart';
// The lot label lookup is shared with F07, so the scanned lot item comes from the same model.
// `ShelfCellLocation` is hidden here: the lot models define their own one.
import 'package:abc_app/features/audits/models/audit_models.dart' hide ShelfCellLocation;
// The shelf models live with the audit scope: F07 picks a shelf position the same way.
import 'package:abc_app/features/audits/models/audit_scope_models.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/models/vendor_return_models.dart';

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
        if (shelfCellId != null) 'shelfCellId': shelfCellId,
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
        if (shelfCellId != null) 'shelfCellId': shelfCellId,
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
  ///
  /// With [focus] the server looks the lot up whatever its status and answers with the tab and
  /// page that hold it (`focus` on the result), so the page can open on the right row.
  Future<ExpiringLotsResult> getExpiringProducts({
    LotStatus? status,
    int skip = 0,
    int take = 50,
    String? shelfCellId,
    String? focus,
  }) async {
    final response = await _dio.get(
      '/inventory/lots/expiring',
      queryParameters: {
        if (status != null) 'status': status.code,
        if (shelfCellId != null) 'shelfCellId': shelfCellId,
        if (focus != null) 'focus': focus,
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

  Future<LotHandling?> getLotHandling(String lotId, String lotItemId) async {
    final response = await _dio.get('/inventory/lots/$lotId/items/$lotItemId/handling');
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final handling = data['handling'];
    return handling is Map<String, dynamic> ? LotHandling.fromJson(handling) : null;
  }

  Future<List<LotHistoryEvent>> getLotHandlingHistory(String lotId, String lotItemId) async {
    final response = await _dio.get('/inventory/lots/$lotId/items/$lotItemId/quarantine');
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final events = <LotHistoryEvent>[];
    for (final item in (data['items'] as List? ?? const [])) {
      if (item is Map<String, dynamic>) events.add(LotHistoryEvent.fromJson(item, isReturn: false));
    }
    for (final item in (data['returns'] as List? ?? const [])) {
      if (item is Map<String, dynamic>) events.add(LotHistoryEvent.fromJson(item, isReturn: true));
    }
    events.sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return events;
  }

  Future<Map<String, dynamic>> quarantineLot(String lotId, String lotItemId, {
    required int quantity, required QuarantineReason reason, String? note,
  }) async {
    final response = await _dio.post('/inventory/lots/$lotId/items/$lotItemId/quarantine', data: {
      'quantity': quantity, 'reason': reason.code, if (note?.trim().isNotEmpty == true) 'note': note!.trim(),
    });
    return (response.data as Map<String, dynamic>?) ?? const {};
  }

  Future<LotHandling?> getLotItemHandling(String lotItemId) async {
    final response = await _dio.get('/inventory/lot-items/handling', queryParameters: {'ids': lotItemId});
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final handling = (data['handling'] as Map?)?[lotItemId];
    return handling is Map<String, dynamic> ? LotHandling.fromJson(handling) : null;
  }

  Future<Map<String, dynamic>?> quarantineVariant(String variantId, {required int quantity, String? note}) async {
    final response = await _dio.post('/inventory/variants/$variantId/quarantine', data: {
      'quantity': quantity, if (note?.trim().isNotEmpty == true) 'note': note!.trim(),
    });
    return (response.data as Map<String, dynamic>?) ?? const {};
  }

  Future<void> releaseVariantQuarantine(String variantId) async {
    await _dio.delete('/inventory/variants/$variantId/quarantine');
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

  /// `GET /vendor-returns/suppliers` — the active suppliers a return slip can go to.
  Future<List<VendorReturnSupplier>> getReturnSuppliers() async {
    final response = await _dio.get('/vendor-returns/suppliers');
    final data = response.data;
    final rows = data is List ? data : (data as Map<String, dynamic>?)?['items'];
    return (rows as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(VendorReturnSupplier.fromJson)
        .toList();
  }

  /// `GET /vendor-returns/lot-source?lotItemId=` — where the lot came from and what is on hand.
  Future<VendorReturnLotSource> getReturnLotSource(String lotItemId) async {
    final response = await _dio.get(
      '/vendor-returns/lot-source',
      queryParameters: {'lotItemId': lotItemId},
    );
    return VendorReturnLotSource.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
  }

  /// `POST /vendor-returns` — writes the slip: the stock leaves and the supplier's debt drops.
  Future<VendorReturnRecord> createVendorReturn({
    required String supplierId,
    String? receiptId,
    required List<({String variantId, String? lotItemId, int returnQty, double returnUnitPrice, String source})> items,
  }) async {
    final response = await _dio.post(
      '/vendor-returns',
      data: {
        'supplierId': supplierId,
        if (receiptId != null) 'receiptId': receiptId,
        'items': items
            .map((line) => {
                  'variantId': line.variantId,
                  if (line.lotItemId != null) 'lotItemId': line.lotItemId,
                  'returnQty': line.returnQty,
                  'returnUnitPrice': line.returnUnitPrice.round(),
                  'source': line.source,
                  'itemCondition': line.source == 'DAMAGED_STOCK' ? 'DAMAGED_QUARANTINE' : 'RESTOCKABLE',
                })
            .toList(),
      },
    );
    return VendorReturnRecord.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
  }

  /// `GET /vendor-returns?search=` — the slips written before, newest first.
  Future<List<VendorReturnRecord>> listVendorReturns({String? search}) async {
    final response = await _dio.get(
      '/vendor-returns',
      queryParameters: {
        'page': 1,
        'pageSize': 20,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final rows = (data['items'] ?? data['data']) as List? ?? const [];
    return rows.whereType<Map<String, dynamic>>().map(VendorReturnRecord.fromJson).toList();
  }

  /// `GET /vendor-returns/:id` — one slip with its lines.
  Future<VendorReturnRecord> getVendorReturn(String id) async {
    final response = await _dio.get('/vendor-returns/$id');
    return VendorReturnRecord.fromJson(
      (response.data as Map<String, dynamic>?) ?? const {},
    );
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
