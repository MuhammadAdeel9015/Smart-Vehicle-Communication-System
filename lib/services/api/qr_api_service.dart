import 'api_client.dart';
import 'api_dtos.dart';

class QrApiService {
  const QrApiService({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<ApiVehicle> validate(String token) async => ApiVehicle.fromJson(
        await _client.post(
          'qr/validate',
          authenticated: false,
          body: {'token': token},
        ),
      ).withoutPrivateFields();
}
