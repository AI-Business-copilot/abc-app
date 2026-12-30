import 'dart:io';

import 'package:dio/dio.dart';
import 'package:abc_app/core/network/api_client.dart';
import 'package:abc_app/features/audits/models/audit_models.dart';

/// Thin Dio wrapper around the F07 stock audit endpoints.
class AuditsService {
  /// How many rows one batch assignment may carry. The server has the same limit.
  static const int maxBatchAssignItems = 500;

  final _dio = ApiClient().dio;

  /// `GET /inventory/audits` — list items do not carry `auditType`.
  /// The `statusCounts` map (keyed by status, plus `ALL`) feeds the counts on the status chips.
  Future<({List<StockAudit> audits, PaginationInfo pagination, Map<String, int> statusCounts})> listAudits({
    String? status,
    String? search,
    int page = 1,
    int pageSize = 20,
  }) async {
    final response = await _dio.get(
      '/inventory/audits',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        'page': page,
        'pageSize': pageSize,
      },
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final items = (data['items'] as List?) ?? const [];
    final counts = (data['statusCounts'] as Map<String, dynamic>?) ?? const {};
    return (
      audits: items
          .whereType<Map<String, dynamic>>()
          .map(StockAudit.fromJson)
          .toList(),
      pagination: PaginationInfo.fromJson(
        (data['pagination'] as Map<String, dynamic>?) ?? const {},
      ),
      statusCounts: counts.map((key, value) => MapEntry(key, value is int ? value : 0)),
    );
  }

  /// `GET /inventory/audits/:id` — the header plus every item.
  Future<StockAudit> getAudit(String auditId) async {
    final response = await _dio.get('/inventory/audits/$auditId');
    return StockAudit.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `GET /inventory/audits/:id/items` — pass `mine` to only get the caller's rows.
  Future<({List<StockAuditItem> items, PaginationInfo pagination})> getAuditItems(
    String auditId, {
    int page = 1,
    int pageSize = 50,
    bool mine = false,
  }) async {
    final response = await _dio.get(
      '/inventory/audits/$auditId/items',
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        if (mine) 'mine': 'true',
      },
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final items = (data['items'] as List?) ?? const [];
    return (
      items: items
          .whereType<Map<String, dynamic>>()
          .map(StockAuditItem.fromJson)
          .toList(),
      pagination: PaginationInfo.fromJson(
        (data['pagination'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  /// `GET /inventory/audits/:id/items/:itemId`
  Future<StockAuditItem> getAuditItem(String auditId, String itemId) async {
    final response = await _dio.get('/inventory/audits/$auditId/items/$itemId');
    return StockAuditItem.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `POST /inventory/audits` — the server generates the audit code.
  ///
  /// The scope decides which rows the audit gets. The rows come without counters, so the owner
  /// assigns them afterwards on the audit detail page.
  Future<StockAudit> createAudit({
    String? note,
    AuditScopeType scopeType = AuditScopeType.fullStore,
    String? categoryId,
    String? shelfCellId,
    List<String> productIds = const [],
    List<String> variantIds = const [],
    List<String> lotItemIds = const [],
    List<AuditItemAssignment> items = const [],
  }) async {
    final response = await _dio.post(
      '/inventory/audits',
      data: {
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        'scopeType': scopeType.code,
        if (scopeType == AuditScopeType.category && categoryId != null)
          'categoryId': categoryId,
        if (scopeType == AuditScopeType.shelf && shelfCellId != null)
          'shelfCellId': shelfCellId,
        if (scopeType == AuditScopeType.manual) ...{
          'productIds': productIds,
          'variantIds': variantIds,
          'lotItemIds': lotItemIds,
        },
        if (items.isNotEmpty)
          'items': items.map((item) => item.toJson()).toList(),
      },
    );
    return StockAudit.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `POST /inventory/audits/:id/items/assign` — owner adds rows.
  Future<int> addItems(String auditId, List<AuditItemAssignment> items) async {
    final response = await _dio.post(
      '/inventory/audits/$auditId/items/assign',
      data: {'items': items.map((item) => item.toJson()).toList()},
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    return (data['added'] as num?)?.toInt() ?? items.length;
  }

  /// `PATCH /inventory/audits/:id/items/:itemId/assign` — owner hands a row to another employee.
  Future<StockAuditItem> reassignItem(
    String auditId,
    String itemId,
    String assignedToUserId, {
    required String secondCounterUserId,
  }) async {
    final response = await _dio.patch(
      '/inventory/audits/$auditId/items/$itemId/assign',
      data: {
        'assignedToUserId': assignedToUserId,
        'secondCounterUserId': secondCounterUserId,
      },
    );
    return StockAuditItem.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `PATCH /inventory/audits/:id/items/assign` — owner puts the same two people on many rows
  /// at once.
  ///
  /// A full store audit generates a row for every lot of the shop, so assigning the counters one
  /// row per request would mean hundreds of requests. The server accepts up to 500 rows per
  /// request, so a bigger audit is sent in chunks.
  Future<int> reassignItems(
    String auditId,
    List<String> itemIds,
    String assignedToUserId, {
    required String secondCounterUserId,
    void Function(int assigned)? onProgress,
  }) async {
    var assigned = 0;
    for (final chunk in _chunks(itemIds, maxBatchAssignItems)) {
      final response = await _dio.patch(
        '/inventory/audits/$auditId/items/assign',
        data: {
          'itemIds': chunk,
          'assignedToUserId': assignedToUserId,
          'secondCounterUserId': secondCounterUserId,
        },
      );
      final data = (response.data as Map<String, dynamic>?) ?? const {};
      assigned += (data['assigned'] as num?)?.toInt() ?? chunk.length;
      onProgress?.call(assigned);
    }
    return assigned;
  }

  /// Splits the rows into chunks the server accepts.
  static List<List<String>> _chunks(List<String> items, int size) {
    final chunks = <List<String>>[];
    for (var i = 0; i < items.length; i += size) {
      final end = i + size > items.length ? items.length : i + size;
      chunks.add(items.sublist(i, end));
    }
    return chunks;
  }

  /// `GET /inventory/audits/:id/items/:itemId/history` — what was counted each time the owner
  /// decided something about the row.
  ///
  /// Only the owner may read it, so a staff member gets a 403 from the server.
  Future<List<AuditItemHistory>> getAuditItemHistory(
    String auditId,
    String itemId,
  ) async {
    final response = await _dio.get('/inventory/audits/$auditId/items/$itemId/history');
    final data = response.data as List? ?? const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(AuditItemHistory.fromJson)
        .toList();
  }

  /// `PATCH /inventory/audits/:id/items/:itemId` — saves the count.
  /// `discrepancyReason` is optional.
  /// `countedDamagedQty` is the broken goods; the total is derived on the server.
  ///
  /// When photos are attached the request goes out as `multipart/form-data`: the photos go into
  /// the `files` field and the count fields are sent as text parts. The `Content-Type:
  /// application/json` base header of [ApiClient] must not reach this request, otherwise Dio
  /// would not add the multipart boundary and the server would reject the body.
  Future<StockAuditItem> updateCount(
    String auditId,
    String itemId, {
    required int countedQty,
    int countedDamagedQty = 0,
    String? discrepancyReason,
    String? lotItemId,
    String? newLotExpirationDate,
    String? newLotManufacturingDate,
    List<File> images = const [],
  }) async {
    if (images.isEmpty) {
      final response = await _dio.patch(
        '/inventory/audits/$auditId/items/$itemId',
        data: {
          'countedQty': countedQty,
          'countedDamagedQty': countedDamagedQty,
          'discrepancyReason': ?discrepancyReason,
          'lotItemId': ?lotItemId,
          'newLotExpirationDate': ?newLotExpirationDate,
          'newLotManufacturingDate': ?newLotManufacturingDate,
        },
      );
      return StockAuditItem.fromJson((response.data as Map<String, dynamic>?) ?? const {});
    }

    final form = FormData();
    form.fields.add(MapEntry('countedQty', countedQty.toString()));
    form.fields.add(MapEntry('countedDamagedQty', countedDamagedQty.toString()));
    if (discrepancyReason != null && discrepancyReason.trim().isNotEmpty) {
      form.fields.add(MapEntry('discrepancyReason', discrepancyReason.trim()));
    }
    if (lotItemId != null) {
      form.fields.add(MapEntry('lotItemId', lotItemId));
    }
    if (newLotExpirationDate != null) {
      form.fields.add(MapEntry('newLotExpirationDate', newLotExpirationDate));
    }
    if (newLotManufacturingDate != null) {
      form.fields.add(MapEntry('newLotManufacturingDate', newLotManufacturingDate));
    }
    for (final file in images) {
      form.files.add(
        MapEntry('files', await MultipartFile.fromFile(file.path)),
      );
    }

    final response = await _dio.patch(
      '/inventory/audits/$auditId/items/$itemId',
      data: form,
      options: Options(
        contentType: 'multipart/form-data',
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    return StockAuditItem.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `GET /inventory/audits/:id/items/:itemId/counts/:countId/images` — the evidence photos of
  /// one counter's count, with fresh signed links.
  Future<List<AuditItemCountImage>> getAuditCountImages(
    String auditId,
    String itemId,
    String countId,
  ) async {
    final response = await _dio.get(
      '/inventory/audits/$auditId/items/$itemId/counts/$countId/images',
    );
    final data = response.data as List? ?? const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(AuditItemCountImage.fromJson)
        .toList();
  }

  /// `POST /inventory/audits/:id/items/:itemId/submit`
  Future<StockAuditItem> submitItem(String auditId, String itemId) async {
    final response = await _dio.post('/inventory/audits/$auditId/items/$itemId/submit');
    return StockAuditItem.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `PATCH /inventory/audits/:id/items/:itemId/approve`
  /// When the two counters disagreed, [countSource] (`FIRST_COUNTER` / `SECOND_COUNTER`) picks
  /// whose number is official.
  Future<ApproveItemResult> approveItem(String auditId, String itemId, {String? countSource}) async {
    final response = await _dio.patch(
      '/inventory/audits/$auditId/items/$itemId/approve',
      data: countSource == null ? null : {'countSource': countSource},
    );
    return ApproveItemResult.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `PATCH /inventory/audits/:id/items/:itemId/reject` — sends the row back for a recount.
  Future<StockAuditItem> rejectItem(String auditId, String itemId, String reason) async {
    final response = await _dio.patch(
      '/inventory/audits/$auditId/items/$itemId/reject',
      data: {'reason': reason},
    );
    return StockAuditItem.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `PATCH /inventory/audits/:id/items/:itemId/recount` — the owner sends a conflicting row
  /// back to BOTH counters so they count again from scratch.
  Future<StockAuditItem> requestRecount(String auditId, String itemId, String reason) async {
    final response = await _dio.patch(
      '/inventory/audits/$auditId/items/$itemId/recount',
      data: {'reason': reason},
    );
    return StockAuditItem.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `PATCH /inventory/audits/:id/start` — the owner starts the counting of a draft.
  /// The SKUs are locked and the snapshot is taken at this moment.
  Future<StockAudit> startAudit(String auditId) async {
    final response = await _dio.patch('/inventory/audits/$auditId/start');
    return StockAudit.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `PATCH /inventory/audits/:id/cancel` — the owner stops a running audit.
  /// The locked SKUs are freed again.
  Future<StockAudit> cancelAudit(String auditId) async {
    final response = await _dio.patch('/inventory/audits/$auditId/cancel');
    return StockAudit.fromJson((response.data as Map<String, dynamic>?) ?? const {});
  }

  /// `DELETE /inventory/audits/:id` — the owner deletes a draft.
  Future<void> deleteAudit(String auditId) async {
    await _dio.delete('/inventory/audits/$auditId');
  }

  /// `DELETE /inventory/audits/:id/items/:itemId` — the owner removes one row of a draft.
  Future<void> deleteAuditItem(String auditId, String itemId) async {
    await _dio.delete('/inventory/audits/$auditId/items/$itemId');
  }

  /// `GET /businesses/members` — the owner assigns rows to these people.
  Future<List<StaffMember>> getMembers() async {
    final response = await _dio.get('/businesses/members');
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final members = (data['members'] as List?) ?? const [];
    return members
        .whereType<Map<String, dynamic>>()
        .map(StaffMember.fromJson)
        .toList();
  }

  /// `GET /products/list` — the product step of the row picker.
  Future<List<AuditProductOption>> getAuditProducts({
    String? search,
    int limit = 60,
  }) async {
    final response = await _dio.get(
      '/products/list',
      queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'q': search.trim(),
        'status': 'active',
        'pageSize': limit,
      },
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final items = (data['items'] as List?) ?? const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(AuditProductOption.fromJson)
        .toList();
  }

  /// `GET /products/templates/:id` — the SKUs of one product.
  Future<List<VariantOption>> getProductVariants(String templateId) async {
    final response = await _dio.get('/products/templates/$templateId');
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final variants = (data['productVariants'] as List?) ?? const [];
    final productName = data['name']?.toString() ?? '';
    return variants
        .whereType<Map<String, dynamic>>()
        .where((variant) => variant['isActive'] != false)
        .map((variant) => VariantOption.fromTemplateJson(variant, productName))
        .toList();
  }

  /// `GET /inventory/variants` — the SKU picker for the row editor.
  Future<List<VariantOption>> getVariants({String? search, int limit = 60}) async {
    final response = await _dio.get(
      '/inventory/variants',
      queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        'limit': limit,
      },
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final items = (data['items'] as List?) ?? const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(VariantOption.fromJson)
        .toList();
  }

  /// `GET /inventory/lots?variantId=` — the existing lots of a SKU.
  Future<List<VariantLot>> getLots(String variantId) async {
    final response = await _dio.get(
      '/inventory/lots',
      queryParameters: {'variantId': variantId},
    );
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final items = (data['items'] as List?) ?? const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(VariantLot.fromJson)
        .toList();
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
