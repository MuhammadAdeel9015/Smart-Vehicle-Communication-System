import 'package:flutter/material.dart';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/models/app_models.dart';
import 'package:smart_vehicle_app/screens/auth_screens.dart';
import 'package:smart_vehicle_app/screens/app_shell.dart';
import 'package:smart_vehicle_app/services/api/api_services.dart';
import 'package:smart_vehicle_app/screens/vehicle_screens.dart';
import 'support/memory_api_token_storage.dart';

void main() {
  testWidgets('OTP screen never treats an arbitrary code as verification', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: const OtpVerificationScreen(email: 'user@example.test'),
      ),
    );

    expect(find.text('Verification unavailable'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(
      find.textContaining('No code can verify an account'),
      findsOneWidget,
    );
  });

  testWidgets('owner can register a vehicle and view its QR', (tester) async {
    await _openRole(tester, AppRole.owner);

    expect(find.text('Hello, Ali'), findsOneWidget);
    await tester.tap(find.text('Vehicles').last);
    await tester.pumpAndSettle();
    expect(find.text('Hello, My vehicles'), findsOneWidget);

    await tester.tap(find.text('Add a vehicle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Kia');
    await tester.enterText(find.byType(TextFormField).at(1), 'Sportage');
    await tester.enterText(find.byType(TextFormField).at(2), '2024');
    await tester.enterText(find.byType(TextFormField).at(3), 'Blue');
    await tester.enterText(find.byType(TextFormField).at(4), 'TST-904');
    await tester.ensureVisible(find.text('Save vehicle and create QR'));
    await tester.tap(find.text('Save vehicle and create QR'));
    await tester.pumpAndSettle();

    expect(find.text('Kia Sportage'), findsOneWidget);
    await tester.tap(find.text('View QR'));
    await tester.pumpAndSettle();
    expect(find.text('Share QR'), findsOneWidget);
    expect(find.text('Save QR'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Live location sharing'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Live location sharing'), findsOneWidget);
  });

  testWidgets('public role opens its own dashboard and sent history', (
    tester,
  ) async {
    await _openRole(tester, AppRole.publicUser);

    expect(find.text('Hello, Ahmed'), findsOneWidget);
    expect(find.text('Open QR scanner'), findsOneWidget);
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();

    expect(find.text('Hello, Sent message history'), findsOneWidget);
    expect(find.text('No sent messages yet'), findsOneWidget);
  });

  testWidgets('public vehicle details do not expose owner controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: const VehicleDetailsScreen(
          vehicle: Vehicle(
            id: '10025',
            make: 'Honda',
            model: 'Civic',
            year: 2022,
            color: 'White',
            plate: 'ABC-123',
          ),
          showOwnerControls: false,
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Send an anonymous message'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Live location sharing'), findsNothing);
    expect(find.text('Send an anonymous message'), findsOneWidget);
    expect(find.text('Report a vehicle issue'), findsOneWidget);
    expect(find.text('ABC-123'), findsNothing);
  });
}

Future<void> _openRole(WidgetTester tester, AppRole role) async {
  final storage = MemoryApiTokenStorage();
  var createdVehicle = false;
  final services = ApiServices(
    config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
    tokenStorage: storage,
    httpClient: MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/auth/login') {
        return _jsonResponse({
          'token': 'test-access-token',
          'user': {
            'id': 'test-user-id',
            'name': role == AppRole.owner ? 'Ali Khan' : 'Ahmed Raza',
            'email': 'demo@example.test',
            'role': switch (role) {
              AppRole.owner => 'owner',
              AppRole.publicUser => 'public',
              AppRole.admin => 'admin',
            },
            'createdAt': '2026-01-01T00:00:00.000Z',
          },
        });
      }
      if (path == '/api/vehicles' && request.method == 'GET') {
        return _jsonResponse(createdVehicle ? [_vehicleJson()] : <Object>[]);
      }
      if (path == '/api/vehicles' && request.method == 'POST') {
        createdVehicle = true;
        return _jsonResponse(_vehicleJson(), statusCode: 201);
      }
      if (path == '/api/vehicles/vehicle-1/qr-token') {
        return _jsonResponse({
          'token': 'header.payload.signature',
          'expiresAt': DateTime.now()
              .add(const Duration(days: 30))
              .toUtc()
              .toIso8601String(),
        }, statusCode: 201);
      }
      if (path == '/api/messages') return _jsonResponse(<Object>[]);
      if (path == '/api/notifications') return _jsonResponse(<Object>[]);
      return http.Response(
        jsonEncode({
          'error': {'code': 'NOT_FOUND', 'message': 'Unexpected test request'},
        }),
        404,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
  addTearDown(services.close);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: AppShell(apiServices: services),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byType(TextFormField).at(0),
    'demo@example.test',
  );
  await tester.enterText(find.byType(TextFormField).at(1), 'demoPass123');
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
}

http.Response _jsonResponse(
  Object data, {
  int statusCode = 200,
}) =>
    http.Response(
      jsonEncode({'data': data}),
      statusCode,
      headers: {'content-type': 'application/json'},
    );

Map<String, Object?> _vehicleJson() => {
      'id': 'vehicle-1',
      'ownerId': 'test-user-id',
      'make': 'Kia',
      'model': 'Sportage',
      'year': 2024,
      'color': 'Blue',
      'plate': 'TST-904',
    };
