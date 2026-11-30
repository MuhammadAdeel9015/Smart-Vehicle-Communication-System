import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/models/app_models.dart';
import 'package:smart_vehicle_app/screens/message_screens.dart';
import 'package:smart_vehicle_app/services/api/api_client.dart';
import 'package:smart_vehicle_app/services/api/message_api_service.dart';

import 'support/memory_api_token_storage.dart';

const _messageId = '11111111-1111-4111-8111-111111111111';
const _vehicleToken = 'signed-vehicle-qr-token';

void main() {
  testWidgets('sends an anonymous message using the authenticated API',
      (tester) async {
    var requestCount = 0;
    final response = Completer<http.Response>();
    final client = _client((request) {
      requestCount++;
      expect(request.method, 'POST');
      expect(request.url.path, '/api/messages');
      expect(request.headers['authorization'], 'Bearer public-session');
      expect(jsonDecode(request.body), {
        'vehicleToken': _vehicleToken,
        'category': 'parking',
        'content': 'Please move your vehicle.',
      });
      return response.future;
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: SendAnonymousMessageScreen(
          vehicle: _vehicle(),
          vehicleToken: _vehicleToken,
          api: MessageApiService(client: client),
        ),
      ),
    );
    await tester.enterText(
      find.byType(TextFormField),
      '  Please move your vehicle.  ',
    );
    await tester.ensureVisible(find.text('Send message'));
    await tester.tap(find.text('Send message'));
    await tester.pump();

    expect(requestCount, 1);
    expect(find.text('Sending...'), findsOneWidget);

    response.complete(
      http.Response(
        jsonEncode({'data': _messageJson()}),
        201,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Message sent'), findsOneWidget);
    expect(
      find.text('Your anonymous message was submitted to the vehicle owner.'),
      findsOneWidget,
    );
  });

  testWidgets('message validation prevents an API submission', (tester) async {
    var requestCount = 0;
    final client = _client((_) async {
      requestCount++;
      return http.Response('{}', 500);
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: SendAnonymousMessageScreen(
          vehicle: _vehicle(),
          vehicleToken: _vehicleToken,
          api: MessageApiService(client: client),
        ),
      ),
    );
    await tester.tap(find.text('Send message'));
    await tester.pumpAndSettle();

    expect(find.text('Please enter at least 8 characters'), findsOneWidget);
    expect(requestCount, 0);
  });

  testWidgets('submits anonymous vehicle complaints through the API',
      (tester) async {
    final client = _client((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/messages/complaints');
      expect(request.headers['authorization'], 'Bearer public-session');
      expect(jsonDecode(request.body), {
        'vehicleToken': _vehicleToken,
        'category': 'other',
        'content': 'Broken mirror on the left side.',
      });
      return http.Response(
        jsonEncode({
          'data': {
            'id': 'complaint-1',
            'vehicleId': 'vehicle-123',
            'category': 'other',
            'content': 'Broken mirror on the left side.',
            'status': 'pending',
            'createdAt': '2026-11-17T09:00:00.000Z',
          },
        }),
        201,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: SubmitComplaintScreen(
          vehicle: _vehicle(),
          vehicleToken: _vehicleToken,
          api: MessageApiService(client: client),
        ),
      ),
    );
    await tester.enterText(
      find.byType(TextFormField),
      'Broken mirror on the left side.',
    );
    await tester.ensureVisible(find.text('Submit report'));
    await tester.tap(find.text('Submit report'));
    await tester.pumpAndSettle();

    expect(find.text('Report submitted'), findsOneWidget);
    expect(find.text('Your anonymous report was received.'), findsOneWidget);
  });

  testWidgets('owner inbox loads messages anonymously and marks opened as read',
      (tester) async {
    final historyResponse = Completer<http.Response>();
    final client = _client((request) async {
      expect(request.headers['authorization'], 'Bearer public-session');
      if (request.method == 'GET') {
        expect(request.url.path, '/api/messages');
        return historyResponse.future;
      }
      expect(request.method, 'PATCH');
      expect(request.url.path, '/api/messages/$_messageId/read');
      return http.Response(
        jsonEncode({'data': _messageJson(isRead: true)}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: MessagesScreen(
          ownerMode: true,
          api: MessageApiService(client: client),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    historyResponse.complete(
      http.Response(
        jsonEncode({
          'data': [
            _messageJson(
              extraFields: const {
                'senderId': 'private-sender-id',
                'ownerId': 'private-owner-id',
                'senderEmail': 'private@example.test',
              },
            ),
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Anonymous sender'), findsOneWidget);
    expect(find.text('Please move your vehicle.'), findsOneWidget);
    expect(find.text('private-sender-id'), findsNothing);
    expect(find.text('private-owner-id'), findsNothing);
    expect(find.text('private@example.test'), findsNothing);
    expect(find.text('Normal'), findsWidgets);

    await tester.tap(find.text('Anonymous sender'));
    await tester.pumpAndSettle();
    expect(find.text('Anonymous sender'), findsOneWidget);
    expect(find.text('private-sender-id'), findsNothing);
    expect(find.text('private-owner-id'), findsNothing);
    expect(find.text('Read'), findsOneWidget);
  });

  testWidgets('classification metadata drives the inbox filters',
      (tester) async {
    final client = _client((request) async {
      expect(request.method, 'GET');
      return http.Response(
        jsonEncode({
          'data': [
            _messageJson(
              extraFields: const {
                'id': 'normal-message',
                'senderRole': 'public',
                'content': 'Could you check the parking sign?',
              },
            ),
            _messageJson(
              extraFields: const {
                'id': 'urgent-message',
                'senderRole': 'public',
                'content': 'There was an accident near the entrance.',
                'classification': {
                  'category': 'urgent',
                  'confidence': 0.96,
                  'reason': 'Vehicle emergency indicators detected.',
                },
              },
            ),
            _messageJson(
              extraFields: const {
                'id': 'spam-message',
                'senderRole': 'public',
                'content': 'You idiot, my car was stolen.',
                'classification': {
                  'category': 'spam',
                  'confidence': 0.98,
                  'reason': 'Contains abusive or insulting language.',
                },
              },
            ),
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: MessagesScreen(
          ownerMode: true,
          api: MessageApiService(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could you check the parking sign?'), findsOneWidget);
    expect(
        find.text('There was an accident near the entrance.'), findsOneWidget);
    expect(find.text('You idiot, my car was stolen.'), findsOneWidget);
    expect(find.text('Parking issue'), findsWidgets);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Normal'));
    await tester.pumpAndSettle();
    expect(find.text('Could you check the parking sign?'), findsOneWidget);
    expect(find.text('There was an accident near the entrance.'), findsNothing);
    expect(find.text('You idiot, my car was stolen.'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();
    expect(
        find.text('There was an accident near the entrance.'), findsOneWidget);
    expect(find.text('You idiot, my car was stolen.'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Urgent'));
    await tester.pumpAndSettle();
    expect(
        find.text('There was an accident near the entrance.'), findsOneWidget);
    expect(find.text('Could you check the parking sign?'), findsNothing);
    expect(find.text('You idiot, my car was stolen.'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Spam'));
    await tester.pumpAndSettle();
    expect(find.text('You idiot, my car was stolen.'), findsOneWidget);
    expect(find.text('There was an accident near the entrance.'), findsNothing);
  });

  testWidgets('owner can reply to a public message using the authenticated API',
      (tester) async {
    var replyRequests = 0;
    final client = _client((request) async {
      if (request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [
              _messageJson(
                extraFields: const {
                  'senderRole': 'public',
                  'classification': {
                    'category': 'normal',
                    'confidence': 0.76,
                    'reason': 'No abusive or urgent indicators detected.',
                  },
                },
              ),
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.method == 'PATCH') {
        expect(request.url.path, '/api/messages/$_messageId/read');
        return http.Response(
          jsonEncode({'data': _messageJson(isRead: true)}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      expect(request.method, 'POST');
      expect(request.url.path, '/api/messages/$_messageId/reply');
      expect(
          jsonDecode(request.body), {'content': 'I will move it right away.'});
      replyRequests++;
      return http.Response(
        jsonEncode({
          'data': _messageJson(
            extraFields: const {
              'id': 'owner-reply',
              'senderRole': 'owner',
              'classification': {
                'category': 'normal',
                'confidence': 0.76,
                'reason': 'No abusive or urgent indicators detected.',
              },
            },
          ),
        }),
        201,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: MessagesScreen(
          ownerMode: true,
          api: MessageApiService(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anonymous sender'));
    await tester.pumpAndSettle();

    expect(find.text('Reply to public user'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField),
      'I will move it right away.',
    );
    await tester.ensureVisible(find.text('Send reply'));
    await tester.tap(find.text('Send reply'));
    await tester.pumpAndSettle();

    expect(replyRequests, 1);
    expect(find.text('Your reply was sent.'), findsOneWidget);
  });

  testWidgets('public history displays an owner reply and its classification',
      (tester) async {
    final client = _client((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/messages');
      return http.Response(
        jsonEncode({
          'data': [
            _messageJson(
              extraFields: const {
                'id': 'owner-reply',
                'senderRole': 'owner',
                'content': 'The road is clear now.',
                'classification': {
                  'category': 'urgent',
                  'confidence': 0.96,
                  'reason': 'Vehicle emergency indicators detected.',
                },
              },
            ),
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: MessagesScreen(
          ownerMode: false,
          api: MessageApiService(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Vehicle owner reply'), findsOneWidget);
    expect(find.text('The road is clear now.'), findsOneWidget);
    expect(find.text('Urgent'), findsWidgets);
  });

  testWidgets('submission API errors are visible without a success screen',
      (tester) async {
    final client = _client((_) async => http.Response(
          jsonEncode({
            'error': {
              'code': 'INVALID_VEHICLE_TOKEN',
              'message': 'The vehicle QR token is invalid or expired',
            },
          }),
          401,
          headers: {'content-type': 'application/json'},
        ));
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: SendAnonymousMessageScreen(
          vehicle: _vehicle(),
          vehicleToken: _vehicleToken,
          api: MessageApiService(client: client),
        ),
      ),
    );
    await tester.enterText(
      find.byType(TextFormField),
      'Please move your vehicle.',
    );
    await tester.ensureVisible(find.text('Send message'));
    await tester.tap(find.text('Send message'));
    await tester.pumpAndSettle();

    expect(
      find.text('The vehicle QR token is invalid or expired'),
      findsOneWidget,
    );
    expect(find.text('Message sent'), findsNothing);
  });

  testWidgets('owner inbox displays API errors and can retry', (tester) async {
    var requestCount = 0;
    final client = _client((_) async {
      requestCount++;
      if (requestCount > 1) {
        return http.Response(
          jsonEncode({'data': <Object>[]}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode({
          'error': {
            'code': 'INTERNAL_ERROR',
            'message': 'Message history is unavailable',
          },
        }),
        503,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: MessagesScreen(
          ownerMode: true,
          api: MessageApiService(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Message history is unavailable'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(requestCount, 2);
    expect(find.text('No messages yet'), findsOneWidget);
  });
}

ApiClient _client(Future<http.Response> Function(http.Request) handler) =>
    ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: MemoryApiTokenStorage()..token = 'public-session',
      httpClient: MockClient(handler),
    );

Map<String, Object?> _messageJson({
  bool isRead = false,
  Map<String, Object?> extraFields = const {},
}) =>
    {
      'id': _messageId,
      'vehicleId': 'vehicle-123',
      'category': 'parking',
      'content': 'Please move your vehicle.',
      'createdAt': '2026-11-17T09:00:00.000Z',
      'isRead': isRead,
      ...extraFields,
    };

Vehicle _vehicle() => const Vehicle(
      id: 'vehicle-123',
      make: 'Honda',
      model: 'Civic',
      year: 2022,
      color: 'White',
      plate: '',
    );
