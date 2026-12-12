import 'package:flutter/foundation.dart';

import '../models/bill.dart';
import '../models/menu_item.dart';
import '../models/menu_variant.dart';
import '../repositories/bill_repository.dart';

class BillProvider extends ChangeNotifier {
  BillProvider(this._repository);
  final BillRepository _repository;

  List<Bill> _tableBills = const [];
  List<Bill> _historyBills = const [];
  Bill? _bill;
  int? _tableId;
  bool _isLoadingTableBills = false;
  bool _isLoadingBill = false;
  bool _isMutating = false;
  bool _isCreating = false;
  bool _isSending = false;
  bool _isLoadingHistory = false;
  bool _historyLoaded = false;
  String? _historyError;
  String? _errorMessage;
  int _tableLoadVersion = 0;
  int? _billLoadingId;
  int? _loadedTableId;

  List<Bill> get tableBills => _tableBills;
  List<Bill> get historyBills => _historyBills;
  bool get isLoadingHistory => _isLoadingHistory;
  bool get historyLoaded => _historyLoaded;
  String? get historyError => _historyError;
  Bill? get bill => _bill;
  bool get isLoading => _isLoadingTableBills || _isLoadingBill;
  bool get isMutating => _isMutating;
  bool get isCreating => _isCreating;
  bool get isSending => _isSending;
  String? get errorMessage => _errorMessage;
  bool hasLoadedBillsFor(int tableId) => _loadedTableId == tableId;

  Future<void> loadHistory({bool force = false}) async {
    if (_isLoadingHistory || (_historyLoaded && !force)) return;
    _isLoadingHistory = true;
    _historyError = null;
    notifyListeners();
    try {
      _historyBills = await _repository.getHistory();
      _historyLoaded = true;
    } catch (error) {
      _historyError = error.toString();
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> loadTableBills(int tableId) async {
    if (_isLoadingTableBills && _tableId == tableId) return;
    if (_tableId != tableId) {
      _tableBills = const [];
      _loadedTableId = null;
    }
    final version = ++_tableLoadVersion;
    _tableId = tableId;
    _isLoadingTableBills = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final bills = await _repository.getTableBills(tableId);
      if (version == _tableLoadVersion) {
        _tableBills = bills;
        _loadedTableId = tableId;
      }
    } catch (error) {
      if (version == _tableLoadVersion) _errorMessage = error.toString();
    } finally {
      if (version == _tableLoadVersion) {
        _isLoadingTableBills = false;
        notifyListeners();
      }
    }
  }

  Future<Bill?> createBill(int tableId) async {
    if (_isCreating) return null;
    _tableId = tableId;
    _isCreating = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final created = await _repository.createBill(tableId);
      _bill = created;
      _upsertTableBill(created);
      return created;
    } catch (error) {
      _errorMessage = error.toString();
      return null;
    } finally {
      _isCreating = false;
      notifyListeners();
    }
  }

  Future<void> loadBill(int billId) async {
    if (_billLoadingId == billId) return;
    _billLoadingId = billId;
    _isLoadingBill = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final loaded = await _repository.getBill(billId);
      if (_billLoadingId == billId) {
        _bill = loaded;
        _upsertTableBill(loaded);
      }
    } catch (error) {
      if (_billLoadingId == billId) _errorMessage = error.toString();
    } finally {
      if (_billLoadingId == billId) {
        _billLoadingId = null;
        _isLoadingBill = false;
        notifyListeners();
      }
    }
  }

  Future<bool> addMenuItem({required MenuItem item, MenuVariant? variant,
    required int quantity, int? volumeMl, int? courseNumber, String? comment}) => _mutate(
        () => _repository.addMenuItem(billId: _requiredBillId, menuItem: item,
          variant: variant, quantity: quantity, volumeMl: volumeMl, courseNumber: courseNumber, comment: comment));

  Future<bool> addCustomItem({required String name, required double price,
    required int quantity, required String station, int? courseNumber, String? comment}) => _mutate(
        () => _repository.addCustomItem(billId: _requiredBillId, name: name, price: price,
          quantity: quantity, station: station, courseNumber: courseNumber, comment: comment));

  Future<bool> updateItem(int itemId, Map<String, dynamic> changes) => _mutate(
        () => _repository.updateItem(billId: _requiredBillId, itemId: itemId, changes: changes));

  Future<bool> deleteItem(int itemId) => _mutate(
        () => _repository.deleteItem(_requiredBillId, itemId));

  Future<bool> updateDiscount(double percent) => _mutate(
        () => _repository.updateDiscount(_requiredBillId, percent));

  Future<bool> payBill() => _mutate(() => _repository.pay(_requiredBillId));

  Future<bool> deleteEmptyBill(int billId) async {
    if (_isMutating) return false;
    _isMutating = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _repository.deleteEmptyBill(billId);
      _tableBills = _tableBills.where((bill) => bill.id != billId).toList();
      if (_bill?.id == billId) _bill = null;
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  int get _requiredBillId => _bill?.id ?? (throw StateError('No bill is selected.'));

  Future<bool> _mutate(Future<Bill> Function() operation) async {
    if (_isMutating || _bill == null) return false;
    _isMutating = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _bill = await operation();
      _upsertTableBill(_bill!);
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<String?> sendToProduction() async {
    if (_isSending || _bill == null) return null;
    _isSending = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final response = await _repository.sendToProduction(_bill!.id);
      await loadBill(_bill!.id);
      return response is Map<String, dynamic> ? response['message'] as String? : null;
    } catch (error) {
      _errorMessage = error.toString();
      return null;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  void _upsertTableBill(Bill bill) {
    if (_tableId != bill.tableId && !_tableBills.any((item) => item.id == bill.id)) return;
    final bills = [..._tableBills];
    final index = bills.indexWhere((item) => item.id == bill.id);
    if (index < 0) {
      bills.insert(0, bill);
    } else {
      bills[index] = bill;
    }
    bills.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _tableBills = bills;
  }
}
