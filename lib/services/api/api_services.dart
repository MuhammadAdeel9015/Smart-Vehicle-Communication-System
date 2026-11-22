import 'package:http/http.dart' as http;

import '../../config/api_config.dart';
import 'api_client.dart';
import 'api_token_storage.dart';
import 'admin_api_service.dart';
import 'auth_api_service.dart';
import 'message_api_service.dart';
import 'notification_api_service.dart';
import 'qr_api_service.dart';
import 'vehicle_api_service.dart';

class ApiServices {
  factory ApiServices({
    ApiConfig? config,
    ApiTokenStorage? tokenStorage,
    http.Client? httpClient,
    SessionExpiredCallback? onSessionExpired,
  }) {
    final storage = tokenStorage ?? SecureApiTokenStorage();
    final client = ApiClient(
      config: config ?? ApiConfig.fromEnvironment(),
      tokenStorage: storage,
      httpClient: httpClient,
      onSessionExpired: onSessionExpired,
    );
    return ApiServices._(storage, client);
  }

  ApiServices._(this.tokenStorage, this.client) {
    admin = AdminApiService(client: client);
    auth = AuthApiService(client: client, tokenStorage: tokenStorage);
    vehicles = VehicleApiService(client: client);
    qr = QrApiService(client: client);
    messages = MessageApiService(client: client);
    notifications = NotificationApiService(client: client);
  }

  final ApiTokenStorage tokenStorage;
  final ApiClient client;
  late final AdminApiService admin;
  late final AuthApiService auth;
  late final VehicleApiService vehicles;
  late final QrApiService qr;
  late final MessageApiService messages;
  late final NotificationApiService notifications;

  void close() => client.close();
}
