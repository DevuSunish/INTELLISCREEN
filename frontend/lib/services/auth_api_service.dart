import '../models/json_utils.dart';
import 'api_client.dart';

class AuthApiService {
  AuthApiService({this._client});

  final ApiClient? _client;
  ApiClient get client => _client ?? ApiClient.shared;

  Future<AuthUser> login({required String email, required String password}) {
    return _authenticate('/auth/login', {'email': email, 'password': password});
  }

  /// Creates an account (role: parent or assessor) and signs it in.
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

  /// Signs in with a Google ID token. For a new account the first call returns
  /// no user, only the Google details; call again with [role] to create it.
  Future<({AuthUser? user, String email, String? fullName})> signInWithGoogle({
    required String idToken,
    String? fullName,
    String? role,
    String? phone,
  }) async {
    final data = await client.post('/auth/google', {
      'id_token': idToken,
      'full_name': ?fullName,
      'role': ?role,
      'phone': ?phone,
    }, authenticated: false);
    final json = client.parse(() => asJsonMap(data));
    if (json['needs_profile'] == true) {
      return client.parse(
        () => (
          user: null,
          email: readString(json, 'email'),
          fullName: json['full_name'] as String?,
        ),
      );
    }
    final user = _signIn(json);
    return (user: user, email: user.email, fullName: user.fullName);
  }

  Future<void> updateProfile({
    required String fullName,
    required String phone,
  }) async {
    final data = await client.put('/auth/me', {
      'full_name': fullName,
      'phone': phone,
    });
    client.session.updateUser(
      client.parse(() => AuthUser.fromJson(asJsonMap(data))),
    );
  }

  Future<void> changePassword({
    required String current,
    required String next,
  }) => client.put('/auth/password', {
    'current_password': current,
    'new_password': next,
  });

  void logout() => client.session.signOut();

  Future<AuthUser> _authenticate(String path, Map<String, String> body) async {
    final data = await client.post(path, body, authenticated: false);
    return _signIn(data);
  }

  AuthUser _signIn(Object? data) {
    final (token, user, expiresIn) = client.parse(() {
      final json = asJsonMap(data);
      final token = readString(json, 'access_token');
      if (token.isEmpty) throw const FormatException('Empty access token');
      return (
        token,
        AuthUser.fromJson(asJsonMap(json['user'])),
        readInt(json, 'expires_in'),
      );
    });
    client.session.signIn(token, user, expiresIn: Duration(seconds: expiresIn));
    return user;
  }

  /// Signs in with the session stored on this device, if there is one.
  ///
  /// The server is asked to confirm it. Without a connection the stored
  /// session is used as is; a rejected token signs the user out.
  Future<AuthUser?> restoreSession() async {
    final stored = await client.session.restore();
    if (stored == null) return null;
    try {
      final data = await client.get('/auth/me');
      final user = client.parse<AuthUser>(
        () => AuthUser.fromJson(asJsonMap(data)),
      );
      client.session.updateUser(user);
      return user;
    } on ApiException catch (error) {
      if (error.isUnauthorized) return null;
      return stored;
    }
  }
}
