import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/services/api/api_client.dart';
import 'package:smart_vehicle_app/services/api/api_exception.dart';
import 'package:smart_vehicle_app/services/api/qr_api_service.dart';
import 'package:smart_vehicle_app/services/api/api_token_storage.dart';

import 'support/memory_api_token_storage.dart';

void main() {
  group('ApiConfig', () {
    test('selects local base URLs for web, Android emulator, and iOS', () {
      expect(
        ApiConfig.forPlatform(isWeb: true, platform: TargetPlatform.android)
            .baseUrl,
        'http://localhost:3000/api/',
      );
      expect(
        ApiConfig.forPlatform(isWeb: false, platform: TargetPlatform.android)
            .baseUrl,
        'http://10.0.2.2:3000/api/',
      );
      expect(
        ApiConfig.forPlatform(isWeb: false, platform: TargetPlatform.iOS)
            .baseUrl,
        'http://localhost:3000/api/',
      );
    });

    test('requires an API base URL without embedded credentials or query', () {
      expect(
        () => ApiConfig.fromBaseUrl('https://user:pass@example.com/api'),
        throwsArgumentError,
      );
      expect(
        () => ApiConfig.fromBaseUrl('https://api.example.com/v1'),
        throwsArgumentError,
      );
    });
  });

  test('sends bearer token and unwraps the standard data envelope', () async {
    final storage = MemoryApiTokenStorage()..token = 'test-jwt';
    final httpClient = MockClient((request) async {
      expect(request.url.toString(), 'http://localhost:3000/api/users/me');
      expect(request.headers['authorization'], 'Bearer test-jwt');
      expect(request.headers['accept'], 'application/json');
      return http.Response(
        jsonEncode({
          'data': {'id': 'user-id'}
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = _client(storage, httpClient);
    addTearDown(client.close);

    expect(await client.get('users/me'), {'id': 'user-id'});
  });

  test('a 401 clears the token and notifies the session-expired callback',
      () async {
    final storage = MemoryApiTokenStorage()..token = 'expired-jwt';
    var sessionExpiredCalls = 0;
    final client = ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: storage,
      httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'error': {'code': 'UNAUTHORIZED', 'message': 'Token expired'},
            }),
            401,
            headers: {'content-type': 'application/json'},
          )),
      onSessionExpired: () => sessionExpiredCalls++,
    );
    addTearDown(client.close);

    await expectLater(
      client.get('users/me'),
      throwsA(
        isA<ApiException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having((error) => error.code, 'code', 'UNAUTHORIZED'),
      ),
    );
    expect(storage.token, isNull);
    expect(sessionExpiredCalls, 1);
  });

  test('a 403 reports authorization failure without clearing a valid session',
      () async {
    final storage = MemoryApiTokenStorage()..token = 'valid-jwt';
    final client = ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: storage,
      httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'error': {'code': 'FORBIDDEN', 'message': 'Owner role required'},
            }),
            403,
            headers: {'content-type': 'application/json'},
          )),
    );
    addTearDown(client.close);

    await expectLater(
      client.get('vehicles'),
      throwsA(isA<ApiException>().having(
        (error) => error.statusCode,
        'statusCode',
        403,
      )),
    );
    expect(storage.token, 'valid-jwt');
  });

  test('network failures are exposed as typed API errors', () async {
    final client = ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: MemoryApiTokenStorage(),
      httpClient:
          MockClient((_) async => throw http.ClientException('offline')),
    );
    addTearDown(client.close);

    await expectLater(
      client.get('health', authenticated: false),
      throwsA(isA<ApiException>().having(
        (error) => error.code,
        'code',
        'NETWORK_ERROR',
      )),
    );
  });

  test('public QR responses discard vehicle owner and registration fields',
      () async {
    final client = ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: MemoryApiTokenStorage()..token = 'existing-session',
      httpClient: MockClient((request) async {
        expect(request.headers.containsKey('authorization'), isFalse);
        return http.Response(
          jsonEncode({
            'data': {
              'id': 'vehicle-id',
              'make': 'Honda',
              'model': 'Civic',
              'year': 2022,
              'color': 'White',
              'plate': 'PRIVATE-123',
              'ownerId': 'private-owner-id',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);
    final service = QrApiService(client: client);

    final vehicle = await service.validate('signed-qr-token');
    expect(vehicle.plate, isNull);
    expect(vehicle.ownerId, isNull);
    expect(vehicle.make, 'Honda');
  });
}

ApiClient _client(ApiTokenStorage storage, http.Client httpClient) => ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: storage,
      httpClient: httpClient,
    );
