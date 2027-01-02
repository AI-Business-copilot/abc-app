import '../models/purchase_models.dart';
import 'purchases_service.dart';

class PurchaseOrderBatch {
  const PurchaseOrderBatch({required this.items, required this.hasMore});
  final List<PurchaseOrder> items;
  final bool hasMore;
}

/// Hai nhóm đơn độc lập, giữ thứ tự máy chủ và phân trang cả sau khi lọc.
class PurchaseOrderFeed {
  PurchaseOrderFeed({
    required this.api,
    required this.pendingOnly,
    this.status,
    this.search,
  });

  static const approvedStatuses = [
    'ORDERED',
    'PARTIALLY_RECEIVED',
    'COMPLETED',
    'CLOSED_SHORT',
  ];

  final PurchasesService api;
  final bool pendingOnly;
  final String? status, search;
  final _buffer = <PurchaseOrder>[];
  final _seen = <String>{};
  int _nextPage = 1;
  bool _sourceHasMore = true;

  bool _matches(PurchaseOrder order) => pendingOnly
      ? order.status == 'DRAFT'
      : approvedStatuses.contains(order.status) &&
          (status == null || order.status == status);

  Future<PurchaseOrderBatch> next({int limit = 20}) async {
    // Chỉ lưu con trỏ khi đọc thành công để lỗi mạng không làm mất một trang.
    final buffer = List<PurchaseOrder>.of(_buffer);
    final seen = Set<String>.of(_seen);
    var nextPage = _nextPage;
    var sourceHasMore = _sourceHasMore;
    while (buffer.length < limit && sourceHasMore) {
      final page = await api.getOrders(
        search: search,
        status: pendingOnly ? 'DRAFT' : status,
        page: nextPage,
        pageSize: 50,
      );
      nextPage = page.page + 1;
      sourceHasMore = page.hasMore && page.items.isNotEmpty;
      for (final order in page.items) {
        if (_matches(order) && seen.add(order.id)) buffer.add(order);
      }
    }

    final items = List<PurchaseOrder>.unmodifiable(buffer.take(limit));
    buffer.removeRange(0, items.length);
    _buffer
      ..clear()
      ..addAll(buffer);
    _seen
      ..clear()
      ..addAll(seen);
    _nextPage = nextPage;
    _sourceHasMore = sourceHasMore;
    return PurchaseOrderBatch(
      items: items,
      hasMore: _buffer.isNotEmpty || _sourceHasMore,
    );
  }
}
