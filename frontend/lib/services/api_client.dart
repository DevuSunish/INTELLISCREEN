import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;

import '../models/json_utils.dart';

/// Location of the INTELLISCREEN backend.
///
/// Override with `--dart-define=INTELLISCREEN_API_URL=http://host:8000/api/v1`.
class ApiConfig {
  static const String _override = String.fromEnvironment(
    'INTELLISCREEN_API_URL',
  );

  static String get baseUrl {
    if (_override.isNotEmpty) return _override;
    // The Android emulator reaches the host machine through 10.0.2.2.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000/api/v1';
    }
    // Linux desktop (and web) talk to a backend on the same machine.
    return 'http://127.0.0.1:8000/api/v1';
  }
}

/// A failed API call with a message suitable for showing to the user.
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  /// True when the server could not be reached (no internet, timeout), so the
  /// request may succeed later.
  final bool isNetworkError;

  const ApiException(
    this.message, {
    this.statusCode,
    this.isNetworkError = false,
  });

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// The signed-in account.
class AuthUser {
  final int id;
  final String email;
  final String role;

  /// Null for accounts created before names were collected.
  final String? fullName;
  final String? phone;

  /// Signs in with Google, so there is no password to change.
  final bool usesGoogle;

  const AuthUser({
    required this.id,
    required this.email,
    required this.role,
    this.fullName,
    this.phone,
    this.usesGoogle = false,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
    id: readInt(json, 'id'),
    email: readString(json, 'email'),
    role: readString(json, 'role'),
    fullName: readOptionalString(json, 'full_name'),
    phone: readOptionalString(json, 'phone'),
    usesGoogle: json['uses_google'] == true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'role': role,
    'full_name': fullName,
    'phone': phone,
    'uses_google': usesGoogle,
  };
}

/// Keeps the signed-in session on the device so the app stays signed in
/// across restarts: Android Keystore / iOS Keychain / libsecret on Linux.
/// Only the access token and the account's own name, email and role are kept;
/// no child data.
class SessionStore {
  SessionStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'intelliscreen_session';
  final FlutterSecureStorage _storage;

  Future<void> save(String token, AuthUser user, DateTime expiresAt) async {
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode({
          'token': token,
          'user': user.toJson(),
          'expires_at': expiresAt.toUtc().toIso8601String(),
        }),
      );
    } catch (error) {
      // Not fatal: the app still works, the user just signs in after a restart.
      debugPrint('Could not store the session: $error');
    }
  }

  /// Stores changed details of the account; the sign-in stays as it is.
  Future<void> updateUser(AuthUser user) async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return;
      final json = asJsonMap(jsonDecode(raw))..['user'] = user.toJson();
      await _storage.write(key: _key, value: jsonEncode(json));
    } catch (error) {
      debugPrint('Could not store the changed account: $error');
    }
  }

  /// The stored session, or null when there is none or it has expired.
  Future<(String, AuthUser)?> load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final json = asJsonMap(jsonDecode(raw));
      final expiresAt = DateTime.parse(readString(json, 'expires_at'));
      if (!expiresAt.isAfter(DateTime.now().toUtc())) {
        await clear();
        return null;
      }
      return (
        readString(json, 'token'),
        AuthUser.fromJson(asJsonMap(json['user'])),
      );
    } catch (error) {
      debugPrint('Could not read the stored session: $error');
      await clear();
      return null;
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (error) {
      debugPrint('Could not clear the stored session: $error');
    }
  }
}

/// Holds the access token. It is also kept in [SessionStore] until it expires
/// or the user signs out, so the app stays signed in across restarts.
class AuthSession extends ChangeNotifier {
  AuthSession({SessionStore? store})
    : _store = store; // ignore: prefer_initializing_formals

  static final AuthSession instance = AuthSession(store: SessionStore());

  /// Null in tests: nothing is persisted.
  final SessionStore? _store;

  String? _token;
  AuthUser? _user;
  bool _expired = false;

  String? get token => _token;
  AuthUser? get user => _user;
  bool get isAuthenticated => _token != null;

  /// True when the session ended because the server rejected the token.
  bool get expired => _expired;

  /// [expiresIn] is the token lifetime the server reported; when given, the
  /// session is stored on the device.
  void signIn(String token, AuthUser user, {Duration? expiresIn}) {
    _token = token;
    _user = user;
    _expired = false;
    if (expiresIn != null) {
      _store?.save(token, user, DateTime.now().toUtc().add(expiresIn));
    }
    notifyListeners();
  }

  /// Takes over details of the account as the server has them now.
  void updateUser(AuthUser user) {
    if (_token == null) return;
    _user = user;
    _store?.updateUser(user);
    notifyListeners();
  }

  /// Restores a stored session. Returns the account, or null if none is stored.
  Future<AuthUser?> restore() async {
    final stored = await _store?.load();
    if (stored == null) return null;
    final (token, user) = stored;
    signIn(token, user);
    return user;
  }

  void signOut() {
    _store?.clear();
    if (_token == null && !_expired) return;
    _token = null;
    _user = null;
    _expired = false;
    notifyListeners();
  }

  void expire() {
    if (_token == null) return;
    _store?.clear();
    _token = null;
    _user = null;
    _expired = true;
    notifyListeners();
  }
}

/// Shared HTTP client: one base URL, bearer token attachment and error handling.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    String? baseUrl,
    AuthSession? session,
    // A free Render server sleeps when idle and takes up to a minute to wake.
    this.timeout = const Duration(seconds: 60),
  }) : _http = httpClient ?? http.Client(),
       baseUrl = baseUrl ?? ApiConfig.baseUrl,
       session = session ?? AuthSession.instance;

  /// Instance used by the app's services; tests may replace it.
  static ApiClient shared = ApiClient();

  final http.Client _http;
  final String baseUrl;
  final AuthSession session;
  final Duration timeout;

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, Object body, {bool authenticated = true}) =>
      _send('POST', path, body: body, authenticated: authenticated);

  Future<dynamic> put(String path, Object body) =>
      _send('PUT', path, body: body);

  Future<dynamic> patch(String path, Object body) =>
      _send('PATCH', path, body: body);

  Future<dynamic> delete(String path) => _send('DELETE', path);

  /// Uploads a file as multipart form field `file`.
  Future<dynamic> putFile(
    String path,
    String filePath, {
    String contentType = 'audio/wav',
  }) => _send('PUT', path, filePath: filePath, fileContentType: contentType);

  /// Runs [parse] on response data, reporting malformed data as an [ApiException].
  T parse<T>(T Function() parse) {
    try {
      return parse();
    } on FormatException {
      throw const ApiException('Unexpected response from the server.');
    }
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    String? filePath,
    String? fileContentType,
    bool authenticated = true,
  }) async {
    final token = session.token;
    if (authenticated && token == null) {
      throw const ApiException('Please sign in to continue.', statusCode: 401);
    }

    var uri = Uri.parse('$baseUrl$path');
    if (query != null) uri = uri.replace(queryParameters: query);

    final http.BaseRequest request;
    if (filePath != null) {
      request = http.MultipartRequest(method, uri)
        ..files.add(
          await http.MultipartFile.fromPath(
            'file',
            filePath,
            contentType: MediaType.parse(
              fileContentType ?? 'application/octet-stream',
            ),
          ),
        );
    } else {
      final jsonRequest = http.Request(method, uri);
      if (body != null) {
        jsonRequest.headers['Content-Type'] = 'application/json';
        jsonRequest.body = jsonEncode(body);
      }
      request = jsonRequest;
    }
    request.headers['Accept'] = 'application/json';
    if (authenticated) request.headers['Authorization'] = 'Bearer $token';

    // Recordings can be large; give uploads more time than ordinary requests.
    final limit = filePath != null ? timeout * 8 : timeout;
    final http.Response response;
    try {
      response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(limit);
    } on TimeoutException {
      throw const ApiException(
        'The INTELLISCREEN server did not respond in time. Please try again.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw ApiException(
        'Cannot reach the INTELLISCREEN server at $baseUrl. '
        'Check that the backend is running, then retry.',
        isNetworkError: true,
      );
    }

    final ok = response.statusCode >= 200 && response.statusCode < 300;
    final Object? decoded;
    try {
      decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    } on FormatException {
      if (ok) throw const ApiException('Unexpected response from the server.');
      throw ApiException(
        'Request failed (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    if (ok) return decoded;

    if (response.statusCode == 401 && authenticated) {
      session.expire();
      throw const ApiException(
        'Your session has expired. Please sign in again.',
        statusCode: 401,
      );
    }
    throw ApiException(
      _errorDetail(decoded) ?? 'Request failed (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  /// Extracts FastAPI's `detail`, which is a string or a list of validation errors.
  static String? _errorDetail(Object? decoded) {
    if (decoded is! Map) return null;
    final detail = decoded['detail'];
    if (detail is String && detail.isNotEmpty) return detail;
    if (detail is List) {
      final messages = detail
          .whereType<Map>()
          .map((error) => error['msg'])
          .whereType<String>()
          .map((message) => message.replaceFirst('Value error, ', ''))
          .toList();
      if (messages.isNotEmpty) return messages.join('\n');
    }
    return null;
  }
}
