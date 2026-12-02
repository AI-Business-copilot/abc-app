class CategoryItem {
  final String id;
  final String name;
  final String? parentId;
  final String? parentName;

  CategoryItem({
    required this.id,
    required this.name,
    this.parentId,
    this.parentName,
  });

  factory CategoryItem.fromJson(Map<String, dynamic> json) {
    final parent = json['parent'];
    return CategoryItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      parentId: json['parentId']?.toString(),
      parentName: parent is Map
          ? parent['name']?.toString()
          : json['parentName']?.toString(),
    );
  }

  static List<CategoryItem> fromResponse(Object? response) {
    Object? payload = response;
    if (payload is Map) {
      payload = payload['items'] ?? payload['data'];
    }
    if (payload is! List) {
      throw const FormatException('API danh mục không trả về danh sách items.');
    }

    final categories = <CategoryItem>[];

    void addCategory(
      Object? value, {
      String? inheritedParentId,
      String? inheritedParentName,
    }) {
      if (value is! Map) {
        throw const FormatException('Dữ liệu danh mục không hợp lệ.');
      }
      final json = Map<String, dynamic>.from(value);
      final item = CategoryItem.fromJson(json);
      if (item.id.isEmpty || item.name.isEmpty) {
        throw const FormatException('Danh mục thiếu id hoặc tên.');
      }

      final category = CategoryItem(
        id: item.id,
        name: item.name,
        parentId: item.parentId ?? inheritedParentId,
        parentName: item.parentName ?? inheritedParentName,
      );
      categories.add(category);

      final children = json['children'] ?? const [];
      if (children is! List) {
        throw const FormatException('Danh sách danh mục con không hợp lệ.');
      }
      for (final child in children) {
        addCategory(
          child,
          inheritedParentId: category.id,
          inheritedParentName: category.name,
        );
      }
    }

    for (final category in payload) {
      addCategory(category);
    }
    return categories;
  }
}

class AttributeValueItem {
  final String id;
  final String value;

  AttributeValueItem({required this.id, required this.value});

  factory AttributeValueItem.fromJson(Map<String, dynamic> json) {
    return AttributeValueItem(
      id: json['id'] ?? '',
      value: json['value'] ?? '',
    );
  }
}

class AttributeItem {
  final String id;
  final String name;
  final List<AttributeValueItem> values;

  AttributeItem({
    required this.id,
    required this.name,
    required this.values,
  });

  factory AttributeItem.fromJson(Map<String, dynamic> json) {
    final rawValues = json['attributeValues'] ?? json['values'] ?? const [];
    if (rawValues is! List) {
      throw const FormatException('Danh sách giá trị thuộc tính không hợp lệ.');
    }
    return AttributeItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      values: rawValues.map((value) {
        if (value is! Map) {
          throw const FormatException('Giá trị thuộc tính không hợp lệ.');
        }
        return AttributeValueItem.fromJson(Map<String, dynamic>.from(value));
      }).toList(),
    );
  }
}
