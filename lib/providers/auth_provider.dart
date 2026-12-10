import 'package:flutter/foundation.dart';

import '../models/user.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';

enum AuthStatus { loading, authenticated, unauthenticated, error }

class AuthProvider extends ChangeNotifier {
  AuthProvider(this._service);

  final AuthService _service;
  AuthStatus _status = AuthStatus.loading;
  User? _user;
  String? _errorMessage;
  bool _requestInProgress = false;

  AuthStatus get status => _status;
  User? get user => _user;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _requestInProgress || _status == AuthStatus.loading;

  Future<void> login(String username, String password) async {
    if (_requestInProgress) return;
    _requestInProgress = true;
    _status = AuthStatus.loading;
    _errorMessage = null;
    notifyListeners();
    try {
      _user = await _service.login(username, password);
      _status = AuthStatus.authenticated;
    } on ApiException catch (error) {
      _user = null;
      _errorMessage = error.message;
      _status = AuthStatus.error;
    } catch (_) {
      _user = null;
      _errorMessage = 'Sign in failed. Please try again.';
      _status = AuthStatus.error;
    } finally {
      _requestInProgress = false;
      notifyListeners();
    }
  }

  Future<void> restoreSession() async {
    if (_requestInProgress) return;
    _requestInProgress = true;
    _status = AuthStatus.loading;
    notifyListeners();
    try {
      _user = await _service.restoreSession();
      _status = _user == null ? AuthStatus.unauthenticated : AuthStatus.authenticated;
      _errorMessage = null;
    } catch (_) {
      _user = null;
      _errorMessage = null;
      _status = AuthStatus.unauthenticated;
    } finally {
      _requestInProgress = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    if (_requestInProgress) return;
    _requestInProgress = true;
    _status = AuthStatus.loading;
    notifyListeners();
    try {
      await _service.logout();
    } finally {
      _user = null;
      _errorMessage = null;
      _status = AuthStatus.unauthenticated;
      _requestInProgress = false;
      notifyListeners();
    }
  }
}
