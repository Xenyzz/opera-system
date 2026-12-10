import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/user.dart';
import 'api_service.dart';

class AuthService {
  AuthService(this._api, {FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _tokenKey = 'opera_access_token';
  final ApiService _api;
  final FlutterSecureStorage _storage;

  Future<User> login(String username, String password) async {
    final response = await _api.postForm('/auth/login', {
      'username': username,
      'password': password,
    });
    if (response is! Map || response['access_token'] is! String) {
      throw const ApiException('Invalid authentication response from server.');
    }
    final token = response['access_token'] as String;
    _api.setToken(token);
    try {
      final user = await _fetchCurrentUser();
      if (!user.isActive) throw const ApiException('This account is inactive.');
      await _storage.write(key: _tokenKey, value: token);
      return user;
    } catch (_) {
      await clearSession();
      rethrow;
    }
  }

  Future<User?> restoreSession() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) return null;
    _api.setToken(token);
    try {
      final user = await _fetchCurrentUser();
      if (!user.isActive) throw const ApiException('This account is inactive.');
      return user;
    } on ApiException {
      await clearSession();
      return null;
    }
  }

  Future<void> logout() => clearSession();

  Future<void> clearSession() async {
    _api.clearToken();
    await _storage.delete(key: _tokenKey);
  }

  Future<User> _fetchCurrentUser() async {
    final response = await _api.get('/auth/me');
    if (response is! Map<String, dynamic>) {
      throw const ApiException('Invalid user profile response from server.');
    }
    return User.fromJson(response);
  }
}
