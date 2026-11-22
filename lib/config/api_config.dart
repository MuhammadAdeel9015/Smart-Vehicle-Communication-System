import 'package:flutter/foundation.dart';

class ApiConfig {
  ApiConfig._(this.baseUri);

  static const _baseUrlOverride = String.fromEnvironment('API_BASE_URL');

  final Uri baseUri;

  String get baseUrl => baseUri.toString();

  factory ApiConfig.fromEnvironment() {
    if (_baseUrlOverride.isNotEmpty) {
      return ApiConfig.fromBaseUrl(_baseUrlOverride);
    }

    if (kIsWeb) {
      return ApiConfig.fromBaseUrl('http://localhost:3000/api');
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return ApiConfig.fromBaseUrl('http://10.0.2.2:3000/api');
    }
    return ApiConfig.fromBaseUrl('http://localhost:3000/api');
  }

  factory ApiConfig.fromBaseUrl(String value) {
    final uri = Uri.parse(value.trim());
    if ((uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !uri.path.replaceFirst(RegExp(r'/+$'), '').endsWith('/api')) {
      throw ArgumentError.value(
        value,
        'value',
        'API base URL must be an HTTP(S) URL ending in /api',
      );
    }

    final normalizedPath = '${uri.path.replaceFirst(RegExp(r'/+$'), '')}/';
    return ApiConfig._(uri.replace(path: normalizedPath));
  }

  static ApiConfig forPlatform({
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    if (isWeb) {
      return ApiConfig.fromBaseUrl('http://localhost:3000/api');
    }
    if (platform == TargetPlatform.android) {
      return ApiConfig.fromBaseUrl('http://10.0.2.2:3000/api');
    }
    return ApiConfig.fromBaseUrl('http://localhost:3000/api');
  }
}
