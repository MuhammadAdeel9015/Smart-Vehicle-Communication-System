import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/screens/vehicle_screens.dart';
import 'package:smart_vehicle_app/services/api/api_client.dart';
import 'package:smart_vehicle_app/services/api/api_exception.dart';
import 'package:smart_vehicle_app/services/api/vehicle_api_service.dart';

import 'support/memory_api_token_storage.dart';

void main() {
  test('lists the authenticated owner vehicles from the API', () async {
    final client = _client((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/vehicles');
      expect(request.headers['authorization'], 'Bearer owner-token');
      return http.Response(
        jsonEncode({
          'data': [_vehicleJson()],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    final vehicles = await VehicleApiService(client: client).listVehicles();

    expect(vehicles, hasLength(1));
    expect(vehicles.single.id, 'vehicle-1');
    expect(vehicles.single.toAppVehicle().plate, 'ABC-123');
  });

  test('creates a vehicle using the existing API payload', () async {
    final client = _client((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/vehicles');
      expect(jsonDecode(request.body), {
        'make': 'Honda',
        'model': 'Civic',
        'year': 2022,
        'color': 'White',
        'plate': 'ABC-123',
      });
      return http.Response(
        jsonEncode({'data': _vehicleJson()}),
        201,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    final vehicle = await VehicleApiService(client: client).createVehicle(
      make: 'Honda',
      model: 'Civic',
      year: 2022,
      color: 'White',
      plate: 'ABC-123',
    );

    expect(vehicle.id, 'vehicle-1');
  });

  testWidgets('vehicle form rejects invalid values before submitting',
      (tester) async {
    var requestCount = 0;
    final client = _client((_) async {
      requestCount++;
      return http.Response('{}', 500);
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: AddVehicleScreen(api: VehicleApiService(client: client)),
      ),
    );
    await tester.tap(find.text('Save vehicle and create QR'));
    await tester.pumpAndSettle();

    expect(find.text('Make is required'), findsOneWidget);
    expect(find.text('Enter a valid model year'), findsOneWidget);
    expect(find.text('Enter a plate number between 3 and 20 characters'),
        findsOneWidget);
    expect(requestCount, 0);
  });

  test('shows API validation errors from vehicle creation', () async {
    final client = _client((_) async => http.Response(
          jsonEncode({
            'error': {
              'code': 'VALIDATION_ERROR',
              'message': 'The plate number is already registered',
            },
          }),
          400,
          headers: {'content-type': 'application/json'},
        ));
    addTearDown(client.close);

    await expectLater(
      VehicleApiService(client: client).createVehicle(
        make: 'Honda',
        model: 'Civic',
        year: 2022,
        color: 'White',
        plate: 'ABC-123',
      ),
      throwsA(isA<ApiException>().having(
        (error) => error.message,
        'message',
        'The plate number is already registered',
      )),
    );
  });
}

ApiClient _client(Future<http.Response> Function(http.Request) handler) =>
    ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: MemoryApiTokenStorage()..token = 'owner-token',
      httpClient: MockClient(handler),
    );

Map<String, Object> _vehicleJson() => {
      'id': 'vehicle-1',
      'make': 'Honda',
      'model': 'Civic',
      'year': 2022,
      'color': 'White',
      'plate': 'ABC-123',
      'ownerId': 'owner-1',
    };
