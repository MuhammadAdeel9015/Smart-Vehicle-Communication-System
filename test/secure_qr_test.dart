import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/models/app_models.dart';
import 'package:smart_vehicle_app/screens/vehicle_screens.dart';
import 'package:smart_vehicle_app/services/api/api_client.dart';
import 'package:smart_vehicle_app/services/api/api_exception.dart';
import 'package:smart_vehicle_app/services/api/qr_api_service.dart';
import 'package:smart_vehicle_app/services/api/vehicle_api_service.dart';

import 'support/memory_api_token_storage.dart';

const _qrToken =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJwdXJwb3NlIjoic21hcnQtdmVoaWNsZS1wdWJsaWMifQ.signed-signature-value';

void main() {
  test('issues a QR token through the authenticated vehicle endpoint',
      () async {
    final client = _client((request) async {
      expect(request.method, 'POST');
      expect(
        request.url.path,
        '/api/vehicles/vehicle-123/qr-token',
      );
      expect(request.headers['authorization'], 'Bearer owner-token');
      expect(request.body, isEmpty);
      return http.Response(
        jsonEncode({'data': _tokenResponse()}),
        201,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    final issued =
        await VehicleApiService(client: client).issueQrToken('vehicle-123');

    expect(issued.token, _qrToken);
  });

  test('public lookup sends only the token and filters private fields',
      () async {
    final client = _client((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/qr/validate');
      expect(request.headers.containsKey('authorization'), isFalse);
      expect(jsonDecode(request.body), {'token': _qrToken});
      return http.Response(
        jsonEncode({
          'data': {
            'id': 'vehicle-123',
            'make': 'Honda',
            'model': 'Civic',
            'year': 2022,
            'color': 'White',
            'plate': 'PRIVATE-123',
            'ownerId': 'private-owner-id',
            'ownerName': 'Private Owner',
            'email': 'private@example.test',
            'ownerPhone': '555-0100',
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    final vehicle = await QrApiService(client: client).validate(_qrToken);

    expect(vehicle.make, 'Honda');
    expect(vehicle.model, 'Civic');
    expect(vehicle.year, 2022);
    expect(vehicle.color, 'White');
    expect(vehicle.plate, isNull);
    expect(vehicle.ownerId, isNull);
    expect(vehicle.ownerPhone, '555-0100');
    expect(vehicle.toAppVehicle().description, '2022  •  White');
  });

  test('public lookup handles a missing owner phone number', () async {
    final client = _client((_) async => http.Response(
          jsonEncode({
            'data': {
              'id': 'vehicle-123',
              'make': 'Honda',
              'model': 'Civic',
              'year': 2022,
              'color': 'White',
              'ownerPhone': null,
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        ));
    addTearDown(client.close);

    final vehicle = await QrApiService(client: client).validate(_qrToken);

    expect(vehicle.ownerPhone, isNull);
  });

  test('invalid QR tokens surface the backend rejection', () async {
    final client = _client((_) async => http.Response(
          jsonEncode({
            'error': {
              'code': 'UNAUTHORIZED',
              'message': 'QR token is invalid or expired',
            },
          }),
          401,
          headers: {'content-type': 'application/json'},
        ));
    addTearDown(client.close);

    await expectLater(
      QrApiService(client: client).validate(_qrToken),
      throwsA(isA<ApiException>()
          .having((error) => error.statusCode, 'statusCode', 401)
          .having((error) => error.message, 'message',
              'QR token is invalid or expired')),
    );
  });

  test('network and server errors are surfaced during public lookup', () async {
    final networkClient = _client(
      (_) async => throw http.ClientException('offline'),
    );
    addTearDown(networkClient.close);
    await expectLater(
      QrApiService(client: networkClient).validate(_qrToken),
      throwsA(isA<ApiException>()
          .having((error) => error.code, 'code', 'NETWORK_ERROR')),
    );

    final serverClient = _client((_) async => http.Response(
          jsonEncode({
            'error': {
              'code': 'INTERNAL_ERROR',
              'message': 'QR lookup unavailable',
            },
          }),
          503,
          headers: {'content-type': 'application/json'},
        ));
    addTearDown(serverClient.close);
    await expectLater(
      QrApiService(client: serverClient).validate(_qrToken),
      throwsA(isA<ApiException>()
          .having((error) => error.statusCode, 'statusCode', 503)),
    );
  });

  testWidgets('owner QR loading resolves to a QR containing the issued token',
      (tester) async {
    final response = Completer<http.Response>();
    final client = _client((request) {
      expect(request.url.path, '/api/vehicles/vehicle-123/qr-token');
      return response.future;
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: VehicleDetailsScreen(
          vehicle: _vehicle(),
          api: VehicleApiService(client: client),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Preparing secure QR code...'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);

    response.complete(
      http.Response(
        jsonEncode({'data': _tokenResponse()}),
        201,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();

    final qr =
        tester.widget<SecureVehicleQrCode>(find.byType(SecureVehicleQrCode));
    expect(qr.token, _qrToken);
    expect(find.text('Permanent QR code - does not expire'), findsOneWidget);
    expect(find.textContaining('Expires '), findsNothing);
    expect(find.text('Share QR'), findsOneWidget);
    expect(find.text('Save QR'), findsOneWidget);
  });

  testWidgets('public vehicle details display the owner phone directly',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: VehicleDetailsScreen(
          vehicle: Vehicle(
            id: 'vehicle-123',
            make: 'Honda',
            model: 'Civic',
            year: 2022,
            color: 'White',
            plate: '',
          ),
          ownerPhone: '555-0100',
          showOwnerControls: false,
        ),
      ),
    );

    expect(find.text('Owner phone'), findsOneWidget);
    expect(find.text('555-0100'), findsOneWidget);
    expect(find.text('Send an anonymous message'), findsOneWidget);
  });

  testWidgets('public vehicle details explain when the owner phone is missing',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: VehicleDetailsScreen(
          vehicle: _vehicle(),
          showOwnerControls: false,
        ),
      ),
    );

    expect(find.text('Phone number unavailable'), findsOneWidget);
  });

  testWidgets('owner QR issuance failure is shown with a retry option',
      (tester) async {
    final client = _client((_) async => http.Response(
          jsonEncode({
            'error': {
              'code': 'INTERNAL_ERROR',
              'message': 'QR issuance unavailable',
            },
          }),
          503,
          headers: {'content-type': 'application/json'},
        ));
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: VehicleDetailsScreen(
          vehicle: _vehicle(),
          api: VehicleApiService(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('QR issuance unavailable'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}

ApiClient _client(Future<http.Response> Function(http.Request) handler) =>
    ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: MemoryApiTokenStorage()..token = 'owner-token',
      httpClient: MockClient(handler),
    );

Map<String, Object> _tokenResponse() => {'token': _qrToken};

Vehicle _vehicle() => const Vehicle(
      id: 'vehicle-123',
      make: 'Honda',
      model: 'Civic',
      year: 2022,
      color: 'White',
      plate: 'PRIVATE-123',
    );
