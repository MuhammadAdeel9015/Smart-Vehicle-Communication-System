import '../../models/app_models.dart';
import 'api_client.dart';
import 'api_dtos.dart';
import 'api_exception.dart';
import 'api_token_storage.dart';

class AuthApiService {
  const AuthApiService({
    required ApiClient client,
    required ApiTokenStorage tokenStorage,
  })  : _client = client,
        _tokenStorage = tokenStorage;

  final ApiClient _client;
  final ApiTokenStorage _tokenStorage;

  Future<ApiUser> register({
    required String name,
    required String email,
    required String password,
    required AppRole role,
    String? phone,
  }) async {
    final apiRole = switch (role) {
      AppRole.owner => 'owner',
      AppRole.publicUser => 'public',
      AppRole.admin => throw ArgumentError.value(
          role,
          'role',
          'Administrator accounts cannot be created through public registration.',
        ),
    };
    final response = await _client.post(
      'auth/register',
      authenticated: false,
      body: {
        'name': name,
        'email': email,
        'password': password,
        'role': apiRole,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
      },
    );
    return _saveSession(response);
  }

  Future<ApiUser> login({
    required String email,
    required String password,
  }) async {
    final response = await _client.post(
      'auth/login',
      authenticated: false,
      body: {'email': email, 'password': password},
    );
    return _saveSession(response);
  }

  Future<ApiUser> currentUser() async {
    if (!await hasSession()) {
      throw const ApiException(
        code: 'NO_SESSION',
        message: 'Sign in is required to load the account profile.',
      );
    }
    return ApiUser.fromJson(await _client.get('auth/me'));
  }

  Future<ApiUser> updateProfile({
    String? name,
    String? email,
    String? phone,
  }) async {
    final changes = <String, Object?>{};
    if (name != null) changes['name'] = name;
    if (email != null) changes['email'] = email;
    if (phone != null) changes['phone'] = phone.isEmpty ? null : phone;
    if (changes.isEmpty) {
      throw ArgumentError('Provide a profile field to update.');
    }
    return ApiUser.fromJson(
      await _client.patch('users/me', body: changes),
    );
  }

  Future<bool> hasSession() async {
    final token = await _tokenStorage.readToken();
    return token != null && token.isNotEmpty;
  }

  Future<void> signOut() => _tokenStorage.clearToken();

  Future<ApiUser> _saveSession(Object? response) async {
    final session = ApiSession.fromJson(response);
    await _tokenStorage.writeToken(session.accessToken);
    return session.user;
  }
}
