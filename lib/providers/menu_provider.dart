import 'package:flutter/foundation.dart';

import '../models/menu_category.dart';
import '../models/menu_item.dart';
import '../repositories/menu_repository.dart';

class MenuProvider extends ChangeNotifier {
  MenuProvider(this._repository);
  final MenuRepository _repository;

  List<MenuItem> _items = const [];
  List<MenuCategory> _categories = const [];
  bool _hasLoaded = false;
  bool _isLoading = false;
  String? _errorMessage;
  List<MenuItem> get items => _items;
  List<MenuCategory> get categories => _categories;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> load({bool force = false}) async {
    if (_isLoading || (_hasLoaded && !force)) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final categoriesFuture = _repository.getCategories();
      final itemsFuture = _repository.getItems();
      final categories = await categoriesFuture;
      final items = await itemsFuture;
      _categories = categories;
      _items = items;
      _hasLoaded = true;
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
