import 'package:abc_app/features/products/models/category_attribute_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CategoryItem.fromResponse', () {
    test('flattens the categories API tree and preserves parent data', () {
      final categories = CategoryItem.fromResponse({
        'stats': {'total': 2},
        'items': [
          {
            'id': 'root',
            'name': 'Thời trang',
            'children': [
              {'id': 'child', 'name': 'Áo', 'children': []},
            ],
          },
        ],
      });

      expect(categories.map((category) => category.id), ['root', 'child']);
      expect(categories[1].parentId, 'root');
      expect(categories[1].parentName, 'Thời trang');
    });

    test('rejects an unexpected categories response shape', () {
      expect(
        () => CategoryItem.fromResponse({'stats': {}}),
        throwsFormatException,
      );
    });
  });

  test('AttributeItem parses backend attributeValues', () {
    final attribute = AttributeItem.fromJson({
      'id': 'size',
      'name': 'Kích cỡ',
      'attributeValues': [
        {'id': 'size-m', 'value': 'M'},
      ],
    });

    expect(attribute.name, 'Kích cỡ');
    expect(attribute.values.single.id, 'size-m');
    expect(attribute.values.single.value, 'M');
  });
}
