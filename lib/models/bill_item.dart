import '../utils/json_number.dart';

class BillItem {
  const BillItem({
    required this.id,
    required this.menuItemId,
    required this.variantId,
    required this.itemName,
    required this.variantName,
    required this.unitPrice,
    required this.pricingMode,
    required this.volumeMl,
    required this.pricePer50Ml,
    required this.quantity,
    required this.lineTotal,
    required this.courseNumber,
    required this.waitMinutes,
    required this.waiterComment,
    required this.targetStation,
    required this.createdAt,
  });

  final int id;
  final int? menuItemId;
  final int? variantId;
  final String itemName;
  final String? variantName;
  final double unitPrice;
  final String pricingMode;
  final int? volumeMl;
  final double? pricePer50Ml;
  final int quantity;
  final double lineTotal;
  final int? courseNumber;
  final int? waitMinutes;
  final String? waiterComment;
  final String targetStation;
  final DateTime createdAt;

  factory BillItem.fromJson(
    Map<String, dynamic> json, {
    String path = 'bill_item',
  }) => BillItem(
    id: jsonInt(json, 'id', path: path),
    menuItemId: jsonNullableInt(json, 'menu_item_id', path: path),
    variantId: jsonNullableInt(json, 'variant_id', path: path),
    itemName: json['item_name'] as String,
    variantName: json['variant_name'] as String?,
    unitPrice: jsonDouble(json, 'unit_price', path: path),
    pricingMode: json['pricing_mode'] as String? ?? 'fixed',
    volumeMl: jsonNullableInt(json, 'volume_ml', path: path),
    pricePer50Ml: json['price_per_50ml'] == null
        ? null
        : jsonDouble(json, 'price_per_50ml', path: path),
    quantity: jsonInt(json, 'quantity', path: path),
    lineTotal: json['line_total'] == null
        ? jsonDouble(json, 'unit_price', path: path) *
              jsonInt(json, 'quantity', path: path)
        : jsonDouble(json, 'line_total', path: path),
    courseNumber: jsonNullableInt(json, 'course_number', path: path),
    waitMinutes: jsonNullableInt(json, 'wait_minutes', path: path),
    waiterComment: json['waiter_comment'] as String?,
    targetStation: json['target_station'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
  );
}
