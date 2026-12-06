import 'package:abc_app/core/network/api_client.dart';
import 'package:abc_app/features/audits/models/audit_scope_models.dart';

/// Reads the shelves of the shop, so an audit can be scoped to one shelf position.
class ShelvesService {
  final _dio = ApiClient().dio;

  /// `GET /inventory/shelves` — every shelf with the positions it holds.
  Future<List<Shelf>> list() async {
    final response = await _dio.get('/inventory/shelves');
    final data = response.data as List? ?? const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Shelf.fromJson)
        .toList();
  }

  /// Every position of the shop that really holds goods, flattened, as the staff read them out
  /// loud.
  ///
  /// An empty position has nothing to count, so it is left out: an audit only covers a position
  /// that has lot items on it.
  Future<List<({ShelfCell cell, Shelf shelf})>> listStockedPositions() async {
    final shelves = await list();
    final rows = <({ShelfCell cell, Shelf shelf})>[];
    for (final shelf in shelves) {
      if (!shelf.isActive) continue;
      for (final cell in shelf.cells) {
        if (cell.isActive && cell.itemCount > 0) rows.add((cell: cell, shelf: shelf));
      }
    }
    return rows;
  }
}
