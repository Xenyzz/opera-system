import '../models/production_order.dart';
import '../services/api_service.dart';

class ProductionRepository {
  ProductionRepository(this._api);
  final ApiService _api;

  Future<List<ProductionOrder>> getActiveOrders() async => _parseOrders(
    await _api.get('/production/orders'),
    path: 'production.orders',
  );

  Future<List<ProductionOrder>> getHistory() async => _parseOrders(
    await _api.get('/production/history'),
    path: 'production.history',
  );

  Future<void> setItemReady({
    required int orderId,
    required int itemId,
    required bool isReady,
  }) async {
    await _api.patchJson('/production/orders/$orderId/items/$itemId/ready', {
      'is_ready': isReady,
    });
  }

  List<ProductionOrder> _parseOrders(dynamic response, {required String path}) {
    if (response is! List) {
      throw ApiException('Invalid $path response from server.');
    }
    return response.asMap().entries.map((entry) {
      final item = entry.value;
      if (item is! Map<String, dynamic>) {
        throw FormatException(
          'Invalid field "$path[${entry.key}]": expected an object.',
        );
      }
      return ProductionOrder.fromJson(item, path: '$path[${entry.key}]');
    }).toList();
  }
}
