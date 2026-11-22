import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config/api_config.dart';
import 'api_exception.dart';
import 'api_token_storage.dart';

typedef SessionExpiredCallback = FutureOr<void> Function();

class ApiClient {
  ApiClient({
    required ApiConfig config,
    required ApiTokenStorage tokenStorage,
    http.Client? httpClient,
    this.onSessionExpired,
    this.timeout = const Duration(seconds: 15),
  })  : _config = config,
        _tokenStorage = tokenStorage,
        _httpClient = httpClient ?? http.Client(),
        _ownsHttpClient = httpClient == null;

  final ApiConfig _config;
  final ApiTokenStorage _tokenStorage;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final SessionExpiredCallback? onSessionExpired;
  final Duration timeout;

  Future<Object?> get(String path, {bool authenticated = true}) =>
      request('GET', path, authenticated: authenticated);

  Future<Object?> post(
    String path, {
    Object? body,
    bool authenticated = true,
  }) =>
      request('POST', path, body: body, authenticated: authenticated);

  Future<Object?> patch(
    String path, {
    Object? body,
    bool authenticated = true,
  }) =>
      request('PATCH', path, body: body, authenticated: authenticated);

  Future<Object?> delete(String path, {bool authenticated = true}) =>
      request('DELETE', path, authenticated: authenticated);

  Future<Object?> request(
    String method,
    String path, {
    Object? body,
    bool authenticated = true,
  }) async {
    final token = authenticated ? await _tokenStorage.readToken() : null;
    final request = http.Request(method, _resolve(path))
      ..headers['Accept'] = 'application/json';
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      final streamed = await _httpClient.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
        code: 'REQUEST_TIMEOUT',
        message: 'The server took too long to respond.',
      );
    } on http.ClientException {
      throw const ApiException(
        code: 'NETWORK_ERROR',
        message: 'Could not connect to the API server.',
      );
    }

    if (response.statusCode == 401 && token != null && token.isNotEmpty) {
      await _tokenStorage.clearToken();
      await onSessionExpired?.call();
    }
    if (response.statusCode == 204) return null;

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw ApiException(
        code: 'INVALID_RESPONSE',
        message: response.statusCode >= 200 && response.statusCode < 300
            ? 'The API returned an invalid response.'
            : 'The API returned an unreadable error response.',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _errorFromResponse(decoded, response.statusCode);
    }

    if (decoded is! Map<String, dynamic> || !decoded.containsKey('data')) {
      throw ApiException(
        code: 'INVALID_RESPONSE',
        message: 'The API response did not contain a data field.',
        statusCode: response.statusCode,
      );
    }
    return decoded['data'];
  }

  void close() {
    if (_ownsHttpClient) _httpClient.close();
  }

  Uri _resolve(String path) {
    final relativePath = path.startsWith('/') ? path.substring(1) : path;
    return _config.baseUri.resolve(relativePath);
  }

  ApiException _errorFromResponse(Object? value, int statusCode) {
    if (value is Map<String, dynamic> &&
        value['error'] is Map<String, dynamic>) {
      final error = value['error'] as Map<String, dynamic>;
      final details = error['details'];
      return ApiException(
        code: error['code'] is String ? error['code'] as String : 'HTTP_ERROR',
        message: error['message'] is String
            ? error['message'] as String
            : 'The API request failed.',
        statusCode: statusCode,
        details: details is List<Object?> ? details : const [],
      );
    }
    return ApiException(
      code: 'HTTP_ERROR',
      message: 'The API request failed.',
      statusCode: statusCode,
    );
  }
}
