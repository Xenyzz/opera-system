import '../models/bill.dart';
import '../models/menu_item.dart';
import '../models/menu_variant.dart';
import '../services/api_service.dart';

class BillRepository {
  BillRepository(this._api);
  final ApiService _api;

  Future<List<Bill>> getTableBills(int tableId) async {
    final response = await _api.get('/bills/table/$tableId');
    if (response is! List) throw const ApiException('Invalid bills response from server.');
    return response.asMap().entries.map((entry) {
      final item = entry.value;
      if (item is! Map<String, dynamic>) {
        throw FormatException('Invalid field "bills[${entry.key}]": expected an object.');
      }
      return Bill.fromJson(item, path: 'bills[${entry.key}]');
    }).toList();
  }

  Future<List<Bill>> getHistory() async {
    final response = await _api.get('/bills/history');
    if (response is! List) {
      throw const ApiException('Invalid bill history response from server.');
    }
    return response.asMap().entries.map((entry) {
      final item = entry.value;
      if (item is! Map<String, dynamic>) {
        throw FormatException(
          'Invalid field "bill_history[${entry.key}]": expected an object.',
        );
      }
      return Bill.fromJson(item, path: 'bill_history[${entry.key}]');
    }).toList();
  }

  Future<Bill> getBill(int billId) async => _parseBill(await _api.get('/bills/$billId'), path: 'bill');

  Future<Bill> createBill(int tableId) async => _parseBill(
        await _api.postJson('/bills', {'table_id': tableId}),
      );

  Future<void> deleteEmptyBill(int billId) async {
    await _api.delete('/bills/$billId');
  }

  Future<Bill> addMenuItem({
    required int billId,
    required MenuItem menuItem,
    MenuVariant? variant,
    required int quantity,
    int? volumeMl,
    int? courseNumber,
    String? comment,
  }) async {
    final body = <String, dynamic>{
      'menu_item_id': menuItem.id,
      'quantity': quantity,
      if (volumeMl != null) 'volume_ml': volumeMl,
      'course_number': courseNumber,
      'waiter_comment': comment,
    };
    if (variant != null) body['variant_id'] = variant.id;
    return _parseBill(await _api.postJson('/bills/$billId/items', body));
  }

  Future<Bill> addCustomItem({
    required int billId,
    required String name,
    required double price,
    required int quantity,
    required String station,
    int? courseNumber,
    String? comment,
  }) async => _parseBill(await _api.postJson('/bills/$billId/items', {
        'custom_name': name,
        'custom_price': price,
        'quantity': quantity,
        'target_station': station,
        'course_number': courseNumber,
        'waiter_comment': comment,
      }));

  Future<Bill> updateItem({required int billId, required int itemId,
    required Map<String, dynamic> changes}) async => _parseBill(
        await _api.patchJson('/bills/$billId/items/$itemId', changes));

  Future<Bill> deleteItem(int billId, int itemId) async => _parseBill(
        await _api.delete('/bills/$billId/items/$itemId'));

  Future<Bill> updateDiscount(int billId, double percent) async => _parseBill(
        await _api.patchJson('/bills/$billId/discount', {'discount_percent': percent}));

  Future<Bill> pay(int billId) async => _parseBill(await _api.patch('/bills/$billId/pay'));

  Future<dynamic> sendToProduction(int billId) => _api.post('/production/bills/$billId/send');

  Bill _parseBill(dynamic response, {String path = 'bill'}) {
    if (response is! Map<String, dynamic>) {
      throw FormatException('Invalid field "$path": expected a JSON object.');
    }
    return Bill.fromJson(response, path: path);
  }
}
