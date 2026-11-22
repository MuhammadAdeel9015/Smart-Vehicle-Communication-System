import 'package:smart_vehicle_app/services/api/api_token_storage.dart';

class MemoryApiTokenStorage implements ApiTokenStorage {
  String? token;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeToken(String value) async {
    token = value;
  }

  @override
  Future<void> clearToken() async {
    token = null;
  }
}
