import '../utils/json_number.dart';

class ProductionOrderItem {
  const ProductionOrderItem({
    required this.id,
    required this.billItemId,
    required this.name,
    required this.variantName,
    required this.quantity,
    required this.pricingMode,
    required this.volumeMl,
    required this.courseNumber,
    required this.waitMinutes,
    required this.waiterComment,
    required this.isReady,
  });

  final int id;
  final int billItemId;
  final String name;
  final String? variantName;
  final int quantity;
  final String pricingMode;
  final int? volumeMl;
  final int? courseNumber;
  final int? waitMinutes;
  final String? waiterComment;
  final bool isReady;

  ProductionOrderItem copyWith({bool? isReady}) => ProductionOrderItem(
    id: id,
    billItemId: billItemId,
    name: name,
    variantName: variantName,
    quantity: quantity,
    pricingMode: pricingMode,
    volumeMl: volumeMl,
    courseNumber: courseNumber,
    waitMinutes: waitMinutes,
    waiterComment: waiterComment,
    isReady: isReady ?? this.isReady,
  );

  factory ProductionOrderItem.fromJson(
    Map<String, dynamic> json, {
    required String path,
  }) {
    final ready = json['is_ready'];
    if (ready is! bool) {
      throw FormatException(
        'Invalid field "$path.is_ready": expected a boolean.',
      );
    }
    return ProductionOrderItem(
      id: jsonInt(json, 'id', path: path),
      billItemId: jsonInt(json, 'bill_item_id', path: path),
      name: json['item_name'] as String,
      variantName: json['variant_name'] as String?,
      quantity: jsonInt(json, 'quantity', path: path),
      pricingMode: json['pricing_mode'] as String? ?? 'fixed',
      volumeMl: jsonNullableInt(json, 'volume_ml', path: path),
      courseNumber: jsonNullableInt(json, 'course_number', path: path),
      waitMinutes: jsonNullableInt(json, 'wait_minutes', path: path),
      waiterComment: json['waiter_comment'] as String?,
      isReady: ready,
    );
  }
}

class ProductionOrder {
  const ProductionOrder({
    required this.id,
    required this.billId,
    required this.tableNumber,
    required this.orderType,
    required this.createdAt,
    required this.updatedAt,
    required this.items,
  });

  final int id;
  final int billId;
  final int tableNumber;
  final String orderType;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<ProductionOrderItem> items;

  ProductionOrder copyWith({List<ProductionOrderItem>? items}) =>
      ProductionOrder(
        id: id,
        billId: billId,
        tableNumber: tableNumber,
        orderType: orderType,
        createdAt: createdAt,
        updatedAt: updatedAt,
        items: items ?? this.items,
      );

  int get readyCount => items.where((item) => item.isReady).length;
  bool get hasNewChanges => updatedAt.isAfter(createdAt);

  factory ProductionOrder.fromJson(
    Map<String, dynamic> json, {
    String path = 'production_order',
  }) {
    final rawItems = json['items'];
    if (rawItems is! List) {
      throw FormatException('Invalid field "$path.items": expected a list.');
    }
    return ProductionOrder(
      id: jsonInt(json, 'id', path: path),
      billId: jsonInt(json, 'bill_id', path: path),
      tableNumber: jsonInt(json, 'table_number', path: path),
      orderType: json['order_type'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      items: rawItems.asMap().entries.map((entry) {
        final item = entry.value;
        if (item is! Map<String, dynamic>) {
          throw FormatException(
            'Invalid field "$path.items[${entry.key}]": expected an object.',
          );
        }
        return ProductionOrderItem.fromJson(
          item,
          path: '$path.items[${entry.key}]',
        );
      }).toList(),
    );
  }
}
