import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/screens/app_shell.dart';
import 'package:smart_vehicle_app/services/api/api_services.dart';

import 'support/memory_api_token_storage.dart';

void main() {
  testWidgets(
      'successful login stores JWT and opens the returned role dashboard',
      (tester) async {
    final responseCompleter = Completer<http.Response>();
    final storage = MemoryApiTokenStorage();
    final services = _createServices(storage, (request) {
      expect(request.url.path, '/api/auth/login');
      expect(request.headers['authorization'], isNull);
      expect(
        jsonDecode(request.body),
        {'email': 'public@example.test', 'password': 'password123'},
      );
      return responseCompleter.future;
    });
    addTearDown(services.close);

    await _openLogin(tester, services);
    await _enterCredentials(
      tester,
      email: 'public@example.test',
      password: 'password123',
    );
    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    responseCompleter.complete(_sessionResponse(role: 'public'));
    await tester.pumpAndSettle();

    expect(storage.token, 'test-access-token');
    expect(find.text('GENERAL PUBLIC WORKSPACE'), findsOneWidget);
    expect(find.text('Scan QR'), findsOneWidget);
  });

  testWidgets('invalid credentials show a clear error and stay on login',
      (tester) async {
    final storage = MemoryApiTokenStorage();
    final services = _createServices(
      storage,
      (_) async => http.Response(
        jsonEncode({
          'error': {
            'code': 'UNAUTHORIZED',
            'message': 'Email or password is incorrect',
          },
        }),
        401,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(services.close);

    await _openLogin(tester, services);
    await _enterCredentials(
      tester,
      email: 'wrong@example.test',
      password: 'wrongpass1',
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('GENERAL PUBLIC WORKSPACE'), findsNothing);
    expect(storage.token, isNull);
  });

  testWidgets('connection failures explain that the API could not be reached',
      (tester) async {
    final storage = MemoryApiTokenStorage();
    final services = _createServices(
      storage,
      (_) async => throw http.ClientException('connection refused'),
    );
    addTearDown(services.close);

    await _openLogin(tester, services);
    await _enterCredentials(
      tester,
      email: 'owner@example.test',
      password: 'password123',
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Could not connect to the server. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Welcome back'), findsOneWidget);
    expect(storage.token, isNull);
  });
}

Future<void> _openLogin(
  WidgetTester tester,
  ApiServices services,
) async {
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
}

Future<void> _enterCredentials(
  WidgetTester tester, {
  required String email,
  required String password,
}) async {
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), password);
}

ApiServices _createServices(
  MemoryApiTokenStorage storage,
  Future<http.Response> Function(http.Request request) handler,
) =>
    ApiServices(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: storage,
      httpClient: MockClient((request) {
        if (request.method == 'GET' &&
            const {
              '/api/messages',
              '/api/notifications',
              '/api/vehicles',
            }.contains(request.url.path)) {
          return Future.value(_dataResponse(<Object>[]));
        }
        return handler(request);
      }),
    );

http.Response _dataResponse(Object data) => http.Response(
      jsonEncode({'data': data}),
      200,
      headers: {'content-type': 'application/json'},
    );

http.Response _sessionResponse({required String role}) => http.Response(
      jsonEncode({
        'data': {
          'token': 'test-access-token',
          'user': {
            'id': 'test-user-id',
            'name': 'Test User',
            'email': 'public@example.test',
            'role': role,
            'createdAt': '2026-01-01T00:00:00.000Z',
          },
        },
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
