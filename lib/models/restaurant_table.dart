import 'table_status.dart';

class RestaurantTable {
  const RestaurantTable({
    required this.id,
    required this.tableNumber,
    required this.status,
    required this.updatedAt,
  });

  final int id;
  final int tableNumber;
  final TableStatus status;
  final DateTime updatedAt;

  factory RestaurantTable.fromJson(Map<String, dynamic> json) => RestaurantTable(
        id: (json['id'] as num).toInt(),
        tableNumber: (json['table_number'] as num).toInt(),
        status: TableStatus.fromApi(json['status'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );
}
