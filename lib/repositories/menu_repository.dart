import '../models/menu_item.dart';
import '../models/menu_category.dart';
import '../services/api_service.dart';

class MenuRepository {
  MenuRepository(this._api);
  final ApiService _api;

  Future<List<MenuCategory>> getCategories() async {
    final response = await _api.get('/menu/categories');
    if (response is! List) {
      throw const ApiException('Invalid menu categories response from server.');
    }
    return response
        .asMap()
        .entries
        .map((entry) {
          final category = entry.value;
          if (category is! Map<String, dynamic>) {
            throw FormatException(
              'Invalid field "menu_categories[${entry.key}]": expected an object.',
            );
          }
          return MenuCategory.fromJson(
            category,
            path: 'menu_categories[${entry.key}]',
          );
        })
        .where((category) => category.isActive)
        .toList();
  }

  Future<List<MenuItem>> getItems() async {
    final response = await _api.get('/menu/items');
    if (response is! List) {
      throw const ApiException('Invalid menu response from server.');
    }
    return response
        .asMap()
        .entries
        .map((entry) {
          final item = entry.value;
          if (item is! Map<String, dynamic>) {
            throw FormatException(
              'Invalid field "menu_items[${entry.key}]": expected an object.',
            );
          }
          return MenuItem.fromJson(item, path: 'menu_items[${entry.key}]');
        })
        .where((item) => item.isActive)
        .toList();
  }
}
