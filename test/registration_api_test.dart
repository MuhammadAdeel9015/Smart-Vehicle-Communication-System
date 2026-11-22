import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/models/app_models.dart';
import 'package:smart_vehicle_app/screens/app_shell.dart';
import 'package:smart_vehicle_app/services/api/api_services.dart';

import 'support/memory_api_token_storage.dart';

void main() {
  testWidgets(
      'successful registration sends supported fields, stores JWT, and opens returned role dashboard',
      (tester) async {
    final responseCompleter = Completer<http.Response>();
    final storage = MemoryApiTokenStorage();
    final services = _createServices(storage, (request) {
      expect(request.url.path, '/api/auth/register');
      expect(request.headers['authorization'], isNull);
      expect(
        jsonDecode(request.body),
        {
          'name': 'Taylor Example',
          'email': 'taylor@example.test',
          'password': 'ValidPass123!',
          'role': 'public',
        },
      );
      return responseCompleter.future;
    });
    addTearDown(services.close);

    await _openRegistration(tester, services);
    await _selectPublicRole(tester);
    await _enterRegistrationDetails(tester);
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    responseCompleter.complete(_sessionResponse(role: 'public'));
    await tester.pumpAndSettle();

    expect(storage.token, 'test-registration-token');
    expect(find.text('GENERAL PUBLIC WORKSPACE'), findsOneWidget);
    expect(find.text('Verification unavailable'), findsNothing);
  });

  testWidgets('invalid registration data is rejected before an API request',
      (tester) async {
    var requestCount = 0;
    final storage = MemoryApiTokenStorage();
    final services = _createServices(storage, (_) async {
      requestCount++;
      return _validationError(['name is required']);
    });
    addTearDown(services.close);

    await _openRegistration(tester, services);
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'taylor@example.test',
    );
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'ValidPass123!',
    );
    await tester.enterText(
      find.byType(TextFormField).at(3),
      'ValidPass123!',
    );
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your full name'), findsOneWidget);
    expect(requestCount, 0);
    expect(storage.token, isNull);
  });

  testWidgets('backend validation errors are presented clearly',
      (tester) async {
    final storage = MemoryApiTokenStorage();
    final services = _createServices(
      storage,
      (_) async => _validationError(['email is invalid']),
    );
    addTearDown(services.close);

    await _openRegistration(tester, services);
    await _enterRegistrationDetails(tester);
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(
      find.text('Please check your details: email is invalid.'),
      findsOneWidget,
    );
    expect(storage.token, isNull);
  });

  testWidgets('existing-account errors suggest signing in', (tester) async {
    final storage = MemoryApiTokenStorage();
    final services = _createServices(
      storage,
      (_) async => http.Response(
        jsonEncode({
          'error': {
            'code': 'EMAIL_EXISTS',
            'message': 'An account already exists',
          },
        }),
        409,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(services.close);

    await _openRegistration(tester, services);
    await _enterRegistrationDetails(tester);
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'An account with this email already exists. Try signing in instead.',
      ),
      findsOneWidget,
    );
    expect(storage.token, isNull);
  });

  testWidgets('connection failures show a useful message', (tester) async {
    final storage = MemoryApiTokenStorage();
    final services = _createServices(
      storage,
      (_) async => throw http.ClientException('connection refused'),
    );
    addTearDown(services.close);

    await _openRegistration(tester, services);
    await _enterRegistrationDetails(tester);
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Could not connect to the server. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(storage.token, isNull);
  });

  testWidgets('server errors are shown without claiming registration succeeded',
      (tester) async {
    final storage = MemoryApiTokenStorage();
    final services = _createServices(
      storage,
      (_) async => http.Response(
        jsonEncode({
          'error': {
            'code': 'INTERNAL_ERROR',
            'message': 'Internal server error',
          },
        }),
        500,
        headers: {'content-type': 'application/json'},
      ),
    );
    addTearDown(services.close);

    await _openRegistration(tester, services);
    await _enterRegistrationDetails(tester);
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Registration could not be completed right now. Please try again later.',
      ),
      findsOneWidget,
    );
    expect(find.text('Create your account'), findsOneWidget);
    expect(storage.token, isNull);
  });
}

Future<void> _openRegistration(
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
  await tester.tap(find.text('New here? Create an account'));
  await tester.pumpAndSettle();
}

Future<void> _selectPublicRole(WidgetTester tester) async {
  await tester.tap(find.byType(DropdownButtonFormField<AppRole>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('General Public').last);
  await tester.pumpAndSettle();
}

Future<void> _enterRegistrationDetails(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField).at(0), 'Taylor Example');
  await tester.enterText(
    find.byType(TextFormField).at(1),
    'taylor@example.test',
  );
  await tester.enterText(
    find.byType(TextFormField).at(2),
    'ValidPass123!',
  );
  await tester.enterText(
    find.byType(TextFormField).at(3),
    'ValidPass123!',
  );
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
          'token': 'test-registration-token',
          'user': {
            'id': 'test-user-id',
            'name': 'Taylor Example',
            'email': 'taylor@example.test',
            'role': role,
            'createdAt': '2026-01-01T00:00:00.000Z',
          },
        },
      }),
      201,
      headers: {'content-type': 'application/json'},
    );

http.Response _validationError(List<String> details) => http.Response(
      jsonEncode({
        'error': {
          'code': 'BAD_REQUEST',
          'message': 'Request validation failed',
          'details': details,
        },
      }),
      400,
      headers: {'content-type': 'application/json'},
    );
