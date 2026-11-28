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

  /// Every position of the shop, flattened, as the staff read them out loud.
  Future<List<({ShelfCell cell, Shelf shelf})>> listActivePositions() async {
    final shelves = await list();
    final rows = <({ShelfCell cell, Shelf shelf})>[];
    for (final shelf in shelves) {
      if (!shelf.isActive) continue;
      for (final cell in shelf.cells) {
        if (cell.isActive) rows.add((cell: cell, shelf: shelf));
      }
    }
    return rows;
  }
}
