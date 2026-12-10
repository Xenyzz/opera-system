import 'package:flutter/foundation.dart';

import '../models/menu_item.dart';
import '../repositories/menu_repository.dart';

class MenuProvider extends ChangeNotifier {
  MenuProvider(this._repository);
  final MenuRepository _repository;

  List<MenuItem> _items = const [];
  bool _isLoading = false;
  String? _errorMessage;
  List<MenuItem> get items => _items;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> load({bool force = false}) async {
    if (_isLoading || (_items.isNotEmpty && !force)) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _items = await _repository.getItems();
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
