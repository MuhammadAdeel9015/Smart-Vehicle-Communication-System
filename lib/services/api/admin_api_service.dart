import '../../models/app_models.dart';
import 'api_client.dart';
import 'api_dtos.dart';

class AdminApiService {
  const AdminApiService({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<ApiAdminDashboard> dashboard() async =>
      ApiAdminDashboard.fromJson(await _client.get('admin/dashboard'));

  Future<List<ApiUser>> listUsers() async => requireJsonList(
        await _client.get('admin/users'),
        'admin user',
        ApiUser.fromJson,
      );

  Future<List<ApiVehicle>> listVehicles() async => requireJsonList(
        await _client.get('admin/vehicles'),
        'admin vehicle',
        ApiVehicle.fromJson,
      );

  Future<List<AppMessage>> listMessages() async => requireJsonList(
        await _client.get('admin/messages'),
        'admin message',
        (item) => appMessageFromApiJson(item, sentByPublic: false),
      );

  Future<List<ApiComplaint>> listComplaints() async => requireJsonList(
        await _client.get('admin/complaints'),
        'complaint',
        ApiComplaint.fromJson,
      );

  Future<ApiComplaint> updateComplaint(
    String id,
    ComplaintStatus status,
  ) async =>
      ApiComplaint.fromJson(
        await _client.patch(
          'admin/complaints/${Uri.encodeComponent(id)}',
          body: {'status': status.name},
        ),
      );
}
