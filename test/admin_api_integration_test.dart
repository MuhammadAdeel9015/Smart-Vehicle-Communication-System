import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_vehicle_app/config/api_config.dart';
import 'package:smart_vehicle_app/models/app_models.dart';
import 'package:smart_vehicle_app/services/api/admin_api_service.dart';
import 'package:smart_vehicle_app/services/api/api_client.dart';
import 'package:smart_vehicle_app/services/api/api_dtos.dart';

import 'support/memory_api_token_storage.dart';

void main() {
  test('admin service reads live resources and updates complaint status',
      () async {
    final client = ApiClient(
      config: ApiConfig.fromBaseUrl('http://localhost:3000/api'),
      tokenStorage: MemoryApiTokenStorage()..token = 'admin-session',
      httpClient: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer admin-session');
        switch ('${request.method} ${request.url.path}') {
          case 'GET /api/admin/dashboard':
            return _jsonResponse({
              'users': 3,
              'vehicles': 2,
              'messages': 4,
              'pendingComplaints': 1,
            });
          case 'GET /api/admin/users':
            return _jsonResponse([_userJson()]);
          case 'GET /api/admin/vehicles':
            return _jsonResponse([_vehicleJson()]);
          case 'GET /api/admin/messages':
            return _jsonResponse([_messageJson()]);
          case 'GET /api/admin/complaints':
            return _jsonResponse([_complaintJson()]);
          case 'PATCH /api/admin/complaints/complaint-1':
            expect(jsonDecode(request.body), {'status': 'resolved'});
            return _jsonResponse(_complaintJson(status: 'resolved'));
          default:
            fail('Unexpected admin request: ${request.method} ${request.url}');
        }
      }),
    );
    addTearDown(client.close);
    final api = AdminApiService(client: client);

    final dashboard = await api.dashboard();
    expect(dashboard.users, 3);
    expect(dashboard.pendingComplaints, 1);
    expect((await api.listUsers()).single.role, AppRole.owner);
    expect((await api.listVehicles()).single.plate, 'ABC-123');
    expect((await api.listMessages()).single.content, 'Please move the car.');
    expect((await api.listComplaints()).single.status, ComplaintStatus.pending);
    expect(
      (await api.updateComplaint('complaint-1', ComplaintStatus.resolved))
          .status,
      ComplaintStatus.resolved,
    );
  });
}

http.Response _jsonResponse(Object data) => http.Response(
      jsonEncode({'data': data}),
      200,
      headers: {'content-type': 'application/json'},
    );

Map<String, Object?> _userJson() => {
      'id': 'user-1',
      'name': 'Owner Example',
      'email': 'owner@example.test',
      'role': 'owner',
      'createdAt': '2026-01-01T00:00:00.000Z',
    };

Map<String, Object?> _vehicleJson() => {
      'id': 'vehicle-1',
      'ownerId': 'user-1',
      'make': 'Honda',
      'model': 'Civic',
      'year': 2022,
      'color': 'White',
      'plate': 'ABC-123',
    };

Map<String, Object?> _messageJson() => {
      'id': 'message-1',
      'vehicleId': 'vehicle-1',
      'category': 'parking',
      'content': 'Please move the car.',
      'createdAt': '2026-01-02T00:00:00.000Z',
      'isRead': false,
      'senderId': 'not-for-admin-display',
    };

Map<String, Object?> _complaintJson({String status = 'pending'}) => {
      'id': 'complaint-1',
      'vehicleId': 'vehicle-1',
      'category': 'other',
      'content': 'The mirror is damaged.',
      'status': status,
      'createdAt': '2026-01-03T00:00:00.000Z',
    };
