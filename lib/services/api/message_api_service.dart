import '../../models/app_models.dart';
import 'api_client.dart';
import 'api_dtos.dart';

class MessageApiService {
  const MessageApiService({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<AppMessage> sendAnonymousMessage({
    required String vehicleToken,
    required MessageCategory category,
    required String content,
  }) async =>
      appMessageFromApiJson(
        await _client.post(
          'messages',
          body: {
            'vehicleToken': vehicleToken,
            'category': category.name,
            'content': content,
          },
        ),
        sentByPublic: true,
      );

  Future<AppMessage> replyToMessage(
    String messageId, {
    required String content,
  }) async =>
      appMessageFromApiJson(
        await _client.post(
          'messages/${Uri.encodeComponent(messageId)}/reply',
          body: {'content': content},
        ),
        sentByPublic: false,
      );

  Future<List<AppMessage>> history({required AppRole role}) async {
    if (role != AppRole.owner && role != AppRole.publicUser) {
      throw ArgumentError.value(
          role, 'role', 'Message history is owner/public only.');
    }
    return requireJsonList(
      await _client.get('messages'),
      'message',
      (item) => appMessageFromApiJson(
        item,
        sentByPublic: true,
      ),
    );
  }

  Future<AppMessage> markRead(String messageId) async => appMessageFromApiJson(
        await _client.patch(
          'messages/${Uri.encodeComponent(messageId)}/read',
        ),
        sentByPublic: true,
      );

  Future<Map<String, dynamic>> submitComplaint({
    required String vehicleToken,
    required MessageCategory category,
    required String content,
  }) async =>
      requireJsonMap(
        await _client.post(
          'messages/complaints',
          body: {
            'vehicleToken': vehicleToken,
            'category': category.name,
            'content': content,
          },
        ),
        'complaint',
      );
}
