import 'package:abc_app/core/network/api_client.dart';
import 'package:abc_app/features/audits/models/audit_scope_models.dart';

/// Reads the categories of the shop, so an audit can be scoped to one category.
class CategoriesService {
  final _dio = ApiClient().dio;

  /// `GET /categories` — the root categories, each with its children.
  Future<List<CategoryNode>> list() async {
    final response = await _dio.get('/categories');
    final data = (response.data as Map<String, dynamic>?) ?? const {};
    final items = (data['items'] as List?) ?? const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(CategoryNode.fromJson)
        .toList();
  }

  /// Every category, with the children indented under their parent. The audit covers a parent
  /// category together with its children, so the parent is what the owner picks.
  Future<List<({String id, String name})>> flatten() async {
    final roots = await list();
    final rows = <({String id, String name})>[];
    for (final root in roots) {
      rows.add((id: root.id, name: root.name));
      for (final child in root.children) {
        rows.add((id: child.id, name: '— ${child.name}'));
      }
    }
    return rows;
  }
}
