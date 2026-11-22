import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/models/app_models.dart';
import 'package:smart_vehicle_app/screens/profile_screens.dart';
import 'package:smart_vehicle_app/services/api/api_client.dart';
import 'package:smart_vehicle_app/services/api/notification_api_service.dart';

import 'support/memory_api_token_storage.dart';

const _notificationId = '11111111-1111-4111-8111-111111111111';

void main() {
  testWidgets('loads authenticated notifications with unread count',
      (tester) async {
    final response = Completer<http.Response>();
    final client = _client((request) {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/notifications');
      expect(request.headers['authorization'], 'Bearer notification-session');
      return response.future;
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: NotificationsScreen(
          role: AppRole.owner,
          api: NotificationApiService(client: client),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    response.complete(
      http.Response(
        jsonEncode({
          'data': [
            _notificationJson(
              extraFields: const {
                'senderId': 'private-sender-id',
                'senderEmail': 'private@example.test',
                'ownerId': 'private-owner-id',
              },
            ),
            _notificationJson(
              id: '22222222-2222-4222-8222-222222222222',
              isRead: true,
              title: 'Message sent',
              body: 'Your message was sent.',
            ),
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 unread'), findsOneWidget);
    expect(find.text('New anonymous message'), findsOneWidget);
    expect(find.text('A public user sent a message about Honda Civic.'),
        findsOneWidget);
    expect(find.text('private-sender-id'), findsNothing);
    expect(find.text('private@example.test'), findsNothing);
    expect(find.text('private-owner-id'), findsNothing);
  });

  testWidgets('app bar badge shows unread notification count', (tester) async {
    final client = _client((_) async => http.Response(
          jsonEncode({
            'data': [
              _notificationJson(),
              _notificationJson(
                id: '22222222-2222-4222-8222-222222222222',
              ),
              _notificationJson(
                id: '33333333-3333-4333-8333-333333333333',
                isRead: true,
              ),
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        ));
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: Scaffold(
          appBar: AppBar(
            actions: [
              NotificationsAction(
                role: AppRole.owner,
                api: NotificationApiService(client: client),
                refreshVersion: 0,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('marking one notification read updates the backend and count',
      (tester) async {
    var historyRequests = 0;
    var markReadRequests = 0;
    final client = _client((request) async {
      expect(request.headers['authorization'], 'Bearer notification-session');
      if (request.method == 'GET') {
        historyRequests++;
        return http.Response(
          jsonEncode({
            'data': [_notificationJson(isRead: historyRequests > 1)],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      expect(request.method, 'PATCH');
      expect(request.url.path, '/api/notifications/$_notificationId/read');
      markReadRequests++;
      return http.Response(
        jsonEncode({
          'data': {'updated': true},
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: NotificationsScreen(
          role: AppRole.owner,
          api: NotificationApiService(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('New anonymous message'));
    await tester.pumpAndSettle();

    expect(markReadRequests, 1);
    expect(historyRequests, 2);
    expect(find.text('0 unread'), findsOneWidget);
    expect(find.text('Notification marked as read.'), findsOneWidget);
  });

  testWidgets('mark all read updates the backend and unread count',
      (tester) async {
    var historyRequests = 0;
    var markAllRequests = 0;
    final client = _client((request) async {
      if (request.method == 'GET') {
        historyRequests++;
        return http.Response(
          jsonEncode({
            'data': [
              _notificationJson(isRead: historyRequests > 1),
              _notificationJson(
                id: '22222222-2222-4222-8222-222222222222',
                isRead: historyRequests > 1,
              ),
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      expect(request.method, 'PATCH');
      expect(request.url.path, '/api/notifications/read-all');
      expect(request.headers['authorization'], 'Bearer notification-session');
      markAllRequests++;
      return http.Response(
        jsonEncode({
          'data': {'updated': true},
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: NotificationsScreen(
          role: AppRole.publicUser,
          api: NotificationApiService(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 unread'), findsOneWidget);

    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();

    expect(markAllRequests, 1);
    expect(historyRequests, 2);
    expect(find.text('0 unread'), findsOneWidget);
    expect(find.text('All notifications marked as read.'), findsOneWidget);
  });

  testWidgets('notification list errors can be retried', (tester) async {
    var listRequests = 0;
    final client = _client((_) async {
      listRequests++;
      if (listRequests == 1) {
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'INTERNAL_ERROR',
              'message': 'Notifications are unavailable',
            },
          }),
          503,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode({'data': <Object>[]}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: NotificationsScreen(
          role: AppRole.owner,
          api: NotificationApiService(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notifications are unavailable'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(listRequests, 2);
    expect(find.text('You are all caught up'), findsOneWidget);
  });

  testWidgets('mark-all API failures are surfaced', (tester) async {
    final client = _client((request) async {
      if (request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'data': [_notificationJson()]
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode({
          'error': {
            'code': 'INTERNAL_ERROR',
            'message': 'Could not mark notifications read',
          },
        }),
        500,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: NotificationsScreen(
          role: AppRole.owner,
          api: NotificationApiService(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();

    expect(find.text('Could not mark notifications read'), findsOneWidget);
    expect(find.text('1 unread'), findsOneWidget);
  });
}

ApiClient _client(Future<http.Response> Function(http.Request) handler) =>
    ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: MemoryApiTokenStorage()..token = 'notification-session',
      httpClient: MockClient(handler),
    );

Map<String, Object?> _notificationJson({
  String id = _notificationId,
  bool isRead = false,
  String title = 'New anonymous message',
  String body = 'A public user sent a message about Honda Civic.',
  Map<String, Object?> extraFields = const {},
}) =>
    {
      'id': id,
      'title': title,
      'body': body,
      'createdAt': '2026-11-17T09:00:00.000Z',
      'isRead': isRead,
      ...extraFields,
    };
