import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/restaurant_table.dart';
import '../repositories/table_repository.dart';

class TableProvider extends ChangeNotifier {
  TableProvider(this._repository);

  final TableRepository _repository;
  List<RestaurantTable> _tables = const [];
  bool _isLoading = false;
  bool _isReleasing = false;
  bool _hasLoaded = false;
  String? _errorMessage;
  Timer? _timer;
  bool _disposed = false;

  List<RestaurantTable> get tables => _tables;
  bool get isLoading => _isLoading;
  bool get isReleasing => _isReleasing;
  bool get hasLoaded => _hasLoaded;
  String? get errorMessage => _errorMessage;
  int get occupiedCount =>
      _tables.where((table) => table.status.name == 'occupied').length;

  Future<void> load({bool showLoading = true}) async {
    if (_isLoading || _disposed) return;
    _isLoading = showLoading;
    _errorMessage = null;
    _notifyIfAlive();
    try {
      _tables = await _repository.getTables();
      _hasLoaded = true;
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      _notifyIfAlive();
    }
  }

  Future<bool> releaseTable(int tableId) async {
    if (_isReleasing || _disposed) return false;
    _isReleasing = true;
    _errorMessage = null;
    _notifyIfAlive();
    try {
      final released = await _repository.releaseTable(tableId);
      _tables = _tables
          .map((table) => table.id == tableId ? released : table)
          .toList();
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isReleasing = false;
      _notifyIfAlive();
    }
  }

  void startAutoRefresh() {
    _timer?.cancel();
    unawaited(load());
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(load(showLoading: false));
    });
  }

  void stopAutoRefresh() {
    _timer?.cancel();
    _timer = null;
  }

  void _notifyIfAlive() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopAutoRefresh();
    super.dispose();
  }
}
