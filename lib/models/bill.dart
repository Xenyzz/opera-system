import 'bill_item.dart';
import '../utils/json_number.dart';

class Bill {
  const Bill({
    required this.id,
    required this.tableId,
    this.tableNumber,
    required this.createdBy,
    required this.status,
    required this.discountPercent,
    required this.createdAt,
    required this.sentAt,
    required this.paidAt,
    required this.paidBy,
    required this.items,
    required this.subtotal,
    required this.discountAmount,
    required this.total,
  });

  final int id;
  final int tableId;
  final int? tableNumber;
  final int createdBy;
  final String status;
  final double discountPercent;
  final DateTime createdAt;
  final DateTime? sentAt;
  final DateTime? paidAt;
  final int? paidBy;
  final List<BillItem> items;
  final double subtotal;
  final double discountAmount;
  final double total;

  bool get isOpen => status == 'open';

  factory Bill.fromJson(Map<String, dynamic> json, {String path = 'bill'}) {
    final rawItems = json['items'];
    if (rawItems is! List) {
      throw FormatException('Invalid field "$path.items": expected a list.');
    }
    return Bill(
        id: jsonInt(json, 'id', path: path),
        tableId: jsonInt(json, 'table_id', path: path),
        tableNumber: json['table_number'] == null
            ? null
            : jsonInt(json, 'table_number', path: path),
        createdBy: jsonInt(json, 'created_by', path: path),
        status: json['status'] as String,
        discountPercent: jsonDouble(json, 'discount_percent', path: path),
        createdAt: DateTime.parse(json['created_at'] as String),
        sentAt: json['sent_at'] == null ? null : DateTime.parse(json['sent_at'] as String),
        paidAt: json['paid_at'] == null ? null : DateTime.parse(json['paid_at'] as String),
        paidBy: jsonNullableInt(json, 'paid_by', path: path),
        items: rawItems.asMap().entries.map((entry) {
          final item = entry.value;
          if (item is! Map<String, dynamic>) {
            throw FormatException('Invalid field "$path.items[${entry.key}]": expected an object.');
          }
          return BillItem.fromJson(item, path: '$path.items[${entry.key}]');
        }).toList(),
        subtotal: jsonDouble(json, 'subtotal', path: path),
        discountAmount: jsonDouble(json, 'discount_amount', path: path),
        total: jsonDouble(json, 'total', path: path),
      );
  }
}
