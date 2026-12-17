import 'dart:convert';
import 'dart:io';

/// Stored instead of a password hash for accounts created with Google.
/// It is not a valid hash, so no password ever matches it.
const String googleAccountHash = 'google';

/// The person behind a verified Google ID token.
typedef GoogleIdentity = ({String email, String? name});

/// Returns the identity, or null if the token must not be trusted.
typedef GoogleTokenVerifier = Future<GoogleIdentity?> Function(String idToken);

/// Checks the claims of a token whose signature Google has already confirmed.
GoogleIdentity? identityFromClaims(
  Map<String, dynamic> claims,
  String clientId, {
  DateTime? now,
}) {
  const issuers = ['accounts.google.com', 'https://accounts.google.com'];
  final expires = int.tryParse('${claims['exp']}');
  final seconds = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
  final email = claims['email'];
  if (claims['aud'] != clientId ||
      !issuers.contains(claims['iss']) ||
      expires == null ||
      expires <= seconds ||
      '${claims['email_verified']}' != 'true' ||
      email is! String ||
      email.isEmpty) {
    return null;
  }
  final name = claims['name'];
  return (
    email: email.trim().toLowerCase(),
    name: name is String ? name : null,
  );
}

/// Verifies ID tokens issued for [clientId] by asking Google.
GoogleTokenVerifier googleTokenVerifier(String clientId) => (idToken) async {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10);
      try {
        final request = await client.getUrl(
          Uri.https('oauth2.googleapis.com', '/tokeninfo', {
            'id_token': idToken,
          }),
        );
        final response = await request.close();
        final body = await response.transform(utf8.decoder).join();
        if (response.statusCode != 200) return null;
        return identityFromClaims(
          jsonDecode(body) as Map<String, dynamic>,
          clientId,
        );
      } finally {
        client.close();
      }
    };
