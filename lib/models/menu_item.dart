import 'menu_variant.dart';
import '../utils/json_number.dart';

class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.itemType,
    required this.categoryId,
    required this.pricingMode,
    required this.sortOrder,
    required this.waitMinutes,
    required this.isActive,
    required this.variants,
  });

  final int id;
  final String name;
  final String? description;
  final double price;
  final String itemType;
  final int? categoryId;
  final String pricingMode;
  final int sortOrder;
  final int? waitMinutes;
  final bool isActive;
  final List<MenuVariant> variants;

  @override
  bool operator ==(Object other) => other is MenuItem && other.id == id;

  @override
  int get hashCode => id.hashCode;

  factory MenuItem.fromJson(
    Map<String, dynamic> json, {
    String path = 'menu_item',
  }) {
    final rawVariants = json['variants'] ?? const <dynamic>[];
    if (rawVariants is! List) {
      throw FormatException('Invalid field "$path.variants": expected a list.');
    }
    return MenuItem(
      id: jsonInt(json, 'id', path: path),
      name: json['name'] as String,
      description: json['description'] as String?,
      price: jsonDouble(json, 'price', path: path),
      itemType: json['item_type'] as String,
      categoryId: jsonNullableInt(json, 'category_id', path: path),
      pricingMode: json['pricing_mode'] as String? ?? 'fixed',
      sortOrder: json['sort_order'] == null
          ? 0
          : jsonInt(json, 'sort_order', path: path),
      waitMinutes: jsonNullableInt(json, 'wait_minutes', path: path),
      isActive: json['is_active'] as bool,
      variants: rawVariants
          .asMap()
          .entries
          .map((entry) {
            final variant = entry.value;
            if (variant is! Map<String, dynamic>) {
              throw FormatException(
                'Invalid field "$path.variants[${entry.key}]": expected an object.',
              );
            }
            return MenuVariant.fromJson(
              variant,
              path: '$path.variants[${entry.key}]',
            );
          })
          .where((variant) => variant.isActive)
          .toList(),
    );
  }
}
