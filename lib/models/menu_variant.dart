import '../utils/json_number.dart';

class MenuVariant {
  const MenuVariant({
    required this.id,
    required this.menuItemId,
    required this.name,
    required this.priceOverride,
    required this.isActive,
  });

  final int id;
  final int menuItemId;
  final String name;
  final double? priceOverride;
  final bool isActive;

  @override
  bool operator ==(Object other) => other is MenuVariant && other.id == id;

  @override
  int get hashCode => id.hashCode;

  factory MenuVariant.fromJson(Map<String, dynamic> json, {String path = 'menu_variant'}) => MenuVariant(
        id: jsonInt(json, 'id', path: path),
        menuItemId: jsonInt(json, 'menu_item_id', path: path),
        name: json['name'] as String,
        priceOverride: jsonNullableDouble(json, 'price_override', path: path),
        isActive: json['is_active'] as bool,
      );
}
