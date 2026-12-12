import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiService {
  ApiService({http.Client? client}) : _client = client ?? http.Client();

  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://100.71.50.101:8000',
  );
  final http.Client _client;
  String? _token;
  Future<void> Function()? onUnauthorized;

  void setToken(String token) => _token = token;
  void clearToken() => _token = null;

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> postForm(String path, Map<String, String> fields) =>
      _send('POST', path, form: fields);
  Future<dynamic> post(String path) => _send('POST', path);
  Future<dynamic> postJson(String path, Map<String, dynamic> body) =>
      _send('POST', path, jsonBody: body);
  Future<dynamic> patchJson(String path, Map<String, dynamic> body) =>
      _send('PATCH', path, jsonBody: body);
  Future<dynamic> patch(String path) => _send('PATCH', path);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(String method, String path,
      {Map<String, String>? form, Map<String, dynamic>? jsonBody}) async {
    final uri = Uri.parse('$baseUrl${path.startsWith('/') ? path : '/$path'}');
    final headers = <String, String>{'Accept': 'application/json'};
    if (_token != null) headers['Authorization'] = 'Bearer $_token';
    if (form != null) headers['Content-Type'] = 'application/x-www-form-urlencoded';
    if (jsonBody != null) headers['Content-Type'] = 'application/json';

    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (form != null) request.bodyFields = form;
      if (jsonBody != null) request.body = jsonEncode(jsonBody);
      final streamed = await _client.send(request).timeout(const Duration(seconds: 15));
      final response = await http.Response.fromStream(streamed);
      dynamic decoded;
      if (response.body.isNotEmpty) {
        try {
          decoded = jsonDecode(utf8.decode(response.bodyBytes));
        } on FormatException {
          decoded = response.body;
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (response.statusCode == 401 && _token != null) {
          await onUnauthorized?.call();
        }
        final detail = decoded is Map ? decoded['detail'] : null;
        throw ApiException(detail is String ? detail : 'HTTP ${response.statusCode}',
            statusCode: response.statusCode);
      }
      return decoded;
    } on ApiException {
      rethrow;
    } on http.ClientException catch (error) {
      debugPrint('API connection error: $error');
      throw const ApiException('Server connection failed. Check network and backend availability.');
    } on TimeoutException {
      throw const ApiException('Server request timed out. Check network and backend availability.');
    } on Exception catch (error) {
      debugPrint('API request error: $error');
      throw const ApiException('Could not contact server. Check your connection.');
    }
  }
}
