import '../models/restaurant_table.dart';
import '../services/api_service.dart';

class TableRepository {
  TableRepository(this._api);

  final ApiService _api;

  Future<List<RestaurantTable>> getTables() async {
    final response = await _api.get('/tables');
    if (response is! List) {
      throw const ApiException('Invalid table list response from server.');
    }
    return response
        .map((item) => RestaurantTable.fromJson(item as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.tableNumber.compareTo(b.tableNumber));
  }

  Future<RestaurantTable> releaseTable(int tableId) async {
    final response = await _api.patch('/tables/$tableId/release');
    if (response is! Map<String, dynamic>) {
      throw const ApiException('Invalid table release response from server.');
    }
    return RestaurantTable.fromJson(response);
  }
}
