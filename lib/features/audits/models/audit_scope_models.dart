// Models for the data a stock audit scope is picked from.
// The shapes mirror `abc-frontend/src/types/shelf.ts` and
// `abc-frontend/src/api/categories.ts`.

/// One position on a shelf: a level and a slot.
class ShelfCell {
  final String id;
  /// The level of the position. Level 1 is the bottom of the shelf.
  final int level;
  /// The position on that level.
  final int slot;
  final bool isActive;
  /// How many lot items sit on this position.
  final int itemCount;

  const ShelfCell({
    required this.id,
    required this.level,
    required this.slot,
    required this.isActive,
    this.itemCount = 0,
  });

  factory ShelfCell.fromJson(Map<String, dynamic> json) {
    return ShelfCell(
      id: json['id']?.toString() ?? '',
      level: _toInt(json['level']),
      slot: _toInt(json['slot']),
      isActive: json['isActive'] != false,
      itemCount: _toInt(json['itemCount']),
    );
  }
}

/// A shelf of the warehouse, with the positions it holds.
class Shelf {
  final String id;
  /// The short code the staff say out loud, e.g. "A2".
  final String code;
  /// A longer name, when the code alone is not enough to tell two shelves apart.
  final String? name;
  final bool isActive;
  final List<ShelfCell> cells;

  const Shelf({
    required this.id,
    required this.code,
    this.name,
    required this.isActive,
    this.cells = const [],
  });

  factory Shelf.fromJson(Map<String, dynamic> json) {
    final rawCells = json['cells'];
    return Shelf(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString(),
      isActive: json['isActive'] != false,
      cells: rawCells is List
          ? rawCells
              .whereType<Map<String, dynamic>>()
              .map(ShelfCell.fromJson)
              .toList()
          : const [],
    );
  }
}

/// One category of the shop, with its children.
class CategoryNode {
  final String id;
  final String name;
  final String? parentId;
  final List<CategoryNode> children;

  const CategoryNode({
    required this.id,
    required this.name,
    this.parentId,
    this.children = const [],
  });

  factory CategoryNode.fromJson(Map<String, dynamic> json) {
    final rawChildren = json['children'];
    return CategoryNode(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      parentId: json['parentId']?.toString(),
      children: rawChildren is List
          ? rawChildren
              .whereType<Map<String, dynamic>>()
              .map(CategoryNode.fromJson)
              .toList()
          : const [],
    );
  }
}

int _toInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}
