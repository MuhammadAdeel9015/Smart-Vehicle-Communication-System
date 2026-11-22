import 'api_client.dart';
import 'api_dtos.dart';

class NotificationApiService {
  const NotificationApiService({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<List<ApiNotification>> listNotifications() async => requireJsonList(
        await _client.get('notifications'),
        'notification',
        ApiNotification.fromJson,
      );

  Future<void> markRead(String notificationId) async {
    await _client.patch(
      'notifications/${Uri.encodeComponent(notificationId)}/read',
    );
  }

  Future<void> markAllRead() async {
    await _client.patch('notifications/read-all');
  }
}
