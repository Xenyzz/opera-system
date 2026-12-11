import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/production_order.dart';
import '../repositories/production_repository.dart';

class ProductionProvider extends ChangeNotifier {
  ProductionProvider(this._repository);
  final ProductionRepository _repository;

  List<ProductionOrder> _activeOrders = const [];
  List<ProductionOrder> _history = const [];
  bool _isLoadingActive = false;
  bool _isLoadingHistory = false;
  bool _activeRequestInProgress = false;
  bool _historyRequestInProgress = false;
  bool _isMutating = false;
  bool _historyLoaded = false;
  bool _disposed = false;
  String? _errorMessage;
  Timer? _timer;

  List<ProductionOrder> get activeOrders => _activeOrders;
  List<ProductionOrder> get history => _history;
  bool get isLoadingActive => _isLoadingActive;
  bool get isLoadingHistory => _isLoadingHistory;
  bool get isMutating => _isMutating;
  String? get errorMessage => _errorMessage;

  Future<void> loadActiveOrders({bool showLoading = true}) async {
    if (_activeRequestInProgress || _disposed) return;
    _activeRequestInProgress = true;
    _isLoadingActive = showLoading;
    _errorMessage = null;
    _notifyIfAlive();
    try {
      _activeOrders = await _repository.getActiveOrders();
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _activeRequestInProgress = false;
      _isLoadingActive = false;
      _notifyIfAlive();
    }
  }

  Future<void> loadHistory({bool showLoading = true}) async {
    if (_historyRequestInProgress || _disposed) return;
    _historyRequestInProgress = true;
    _isLoadingHistory = showLoading;
    _errorMessage = null;
    _notifyIfAlive();
    try {
      _history = await _repository.getHistory();
      _historyLoaded = true;
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _historyRequestInProgress = false;
      _isLoadingHistory = false;
      _notifyIfAlive();
    }
  }

  Future<bool> setItemReady({
    required int orderId,
    required int itemId,
    required bool isReady,
  }) async {
    if (_isMutating || _disposed) return false;
    _isMutating = true;
    _errorMessage = null;
    _notifyIfAlive();
    try {
      await _repository.setItemReady(
        orderId: orderId,
        itemId: itemId,
        isReady: isReady,
      );
      _applyReadyState(orderId, itemId, isReady);
      await loadActiveOrders(showLoading: false);
      if (_historyLoaded) await loadHistory(showLoading: false);
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isMutating = false;
      _notifyIfAlive();
    }
  }

  void _applyReadyState(int orderId, int itemId, bool isReady) {
    ProductionOrder? changedOrder;
    ProductionOrder update(ProductionOrder order) {
      if (order.id != orderId) return order;
      final updated = order.copyWith(
        items: order.items
            .map(
              (item) =>
                  item.id == itemId ? item.copyWith(isReady: isReady) : item,
            )
            .toList(),
      );
      changedOrder = updated;
      return updated;
    }

    _activeOrders = _activeOrders.map(update).toList();
    _history = _history.map(update).toList();
    if (changedOrder == null) return;

    final isComplete =
        changedOrder!.items.isNotEmpty &&
        changedOrder!.items.every((item) => item.isReady);
    if (isComplete) {
      _activeOrders = _activeOrders
          .where((order) => order.id != orderId)
          .toList();
      if (_historyLoaded) {
        _history = [
          changedOrder!,
          ..._history.where((order) => order.id != orderId),
        ];
      }
    } else {
      _history = _history.where((order) => order.id != orderId).toList();
      if (!_activeOrders.any((order) => order.id == orderId)) {
        _activeOrders = [..._activeOrders, changedOrder!]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      } else {
        _activeOrders = _activeOrders
            .map((order) => order.id == orderId ? changedOrder! : order)
            .toList();
      }
    }
    _notifyIfAlive();
  }

  void startPolling() {
    _timer?.cancel();
    unawaited(loadActiveOrders());
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(loadActiveOrders(showLoading: false));
      if (_historyLoaded) unawaited(loadHistory(showLoading: false));
    });
  }

  void stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  void _notifyIfAlive() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    super.dispose();
  }
}
