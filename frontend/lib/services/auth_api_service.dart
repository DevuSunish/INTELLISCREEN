import '../models/json_utils.dart';
import 'api_client.dart';

class AuthApiService {
  AuthApiService({this._client});

  final ApiClient? _client;
  ApiClient get client => _client ?? ApiClient.shared;

  Future<AuthUser> login({
    required String email,
    required String password,
  }) {
    return _authenticate('/auth/login', {'email': email, 'password': password});
  }

  /// Creates an account (role: parent, teacher or assessor) and signs it in.
  Future<AuthUser> register({
    required String fullName,
    required String email,
    required String password,
    required String role,
    String? phone,
  }) {
    return _authenticate('/auth/register', {
      'full_name': fullName,
      'email': email,
      'password': password,
      'role': role,
      'phone': ?phone,
    });
  }

  void logout() => client.session.signOut();

  Future<AuthUser> _authenticate(String path, Map<String, String> body) async {
    final data = await client.post(path, body, authenticated: false);
    final (token, user) = client.parse(() {
      final json = asJsonMap(data);
      final token = readString(json, 'access_token');
      if (token.isEmpty) throw const FormatException('Empty access token');
      return (token, AuthUser.fromJson(asJsonMap(json['user'])));
    });
    client.session.signIn(token, user);
    return user;
  }
}
