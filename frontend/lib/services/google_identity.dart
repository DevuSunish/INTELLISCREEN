import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Gets a Google ID token from the account chooser on the device.
class GoogleIdentity {
  /// The "Web application" OAuth client ID; the server checks tokens against it.
  /// Pass `--dart-define=GOOGLE_SERVER_CLIENT_ID=...` to turn Google sign-in on.
  static const String serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  /// Replaceable, so tests can run without Google.
  static GoogleIdentity shared = GoogleIdentity();

  Future<void>? _setup;

  bool get isAvailable =>
      serverClientId.isNotEmpty &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  /// Null when the person closes the account chooser.
  Future<String?> idToken() async {
    final google = GoogleSignIn.instance;
    await (_setup ??= google.initialize(serverClientId: serverClientId));
    // Ask which account to use each time: devices are often shared.
    await google.signOut();
    try {
      final account = await google.authenticate();
      return account.authentication.idToken;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }
}
