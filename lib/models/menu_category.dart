import '../utils/json_number.dart';

class MenuCategory {
  const MenuCategory({
    required this.id,
    required this.slug,
    required this.name,
    required this.parentId,
    required this.sortOrder,
    required this.isActive,
  });

  final int id;
  final String slug;
  final String name;
  final int? parentId;
  final int sortOrder;
  final bool isActive;

  factory MenuCategory.fromJson(
    Map<String, dynamic> json, {
    String path = 'menu_category',
  }) {
    final isActive = json['is_active'];
    if (isActive is! bool) {
      throw FormatException(
        'Invalid field "$path.is_active": expected a boolean.',
      );
    }
    return MenuCategory(
      id: jsonInt(json, 'id', path: path),
      slug: json['slug'] as String,
      name: json['name'] as String,
      parentId: jsonNullableInt(json, 'parent_id', path: path),
      sortOrder: jsonInt(json, 'sort_order', path: path),
      isActive: isActive,
    );
  }
}
