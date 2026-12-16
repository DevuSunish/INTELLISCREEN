import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

class InvalidTokenError implements Exception {
  final String reason;
  const InvalidTokenError(this.reason);

  @override
  String toString() => 'InvalidTokenError: $reason';
}

/// Password hashing (PBKDF2-HMAC-SHA256) and HS256 JWT signing/verification.
class SecurityService {
  static const String _hashAlgorithm = 'pbkdf2_sha256';
  static final Random _random = Random.secure();

  final List<int> _tokenSecret;
  final int accessTokenExpireMinutes;
  final int passwordHashIterations;
  late final String _dummyHash;

  SecurityService({
    required List<int> tokenSecret,
    this.accessTokenExpireMinutes = 60 * 24 * 7,
    this.passwordHashIterations = 600000,
  }) : _tokenSecret = List<int>.unmodifiable(tokenSecret) {
    _dummyHash = hashPassword(_randomUrlSafeToken(16));
  }

  /// Resolves the signing secret from config, or reads/generates `.intelliscreen_secret`.
  factory SecurityService.fromConfig({
    String? configuredSecret,
    required File secretFile,
    int accessTokenExpireMinutes = 60 * 24 * 7,
    int passwordHashIterations = 600000,
  }) {
    List<int> secretBytes;
    if (configuredSecret != null && configuredSecret.isNotEmpty) {
      secretBytes = utf8.encode(configuredSecret);
    } else if (secretFile.existsSync() &&
        secretFile.readAsStringSync().trim().isNotEmpty) {
      secretBytes = utf8.encode(secretFile.readAsStringSync().trim());
    } else {
      final generated = _randomUrlSafeToken(48);
      secretFile.parent.createSync(recursive: true);
      secretFile.writeAsStringSync(generated);
      if (!Platform.isWindows) {
        Process.runSync('chmod', ['600', secretFile.path]);
      }
      secretBytes = utf8.encode(generated);
    }
    return SecurityService(
      tokenSecret: secretBytes,
      accessTokenExpireMinutes: accessTokenExpireMinutes,
      passwordHashIterations: passwordHashIterations,
    );
  }

  static String _randomUrlSafeToken(int byteLength) {
    final bytes = Uint8List.fromList(
      List<int>.generate(byteLength, (_) => _random.nextInt(256)),
    );
    return _b64Encode(bytes);
  }

  static String _b64Encode(List<int> data) =>
      base64Url.encode(data).replaceAll('=', '');

  static Uint8List _b64Decode(String value) {
    final padding = (-value.length) % 4;
    final padded = value + ('=' * padding);
    return Uint8List.fromList(base64Url.decode(padded));
  }

  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static Uint8List _pbkdf2Sha256(
    List<int> password,
    List<int> salt,
    int iterations, {
    int keyLength = 32,
  }) {
    final hmac = Hmac(sha256, password);
    const hashLen = 32;
    final blockCount = (keyLength + hashLen - 1) ~/ hashLen;
    final result = BytesBuilder(copy: false);

    for (var block = 1; block <= blockCount; block++) {
      final blockInput = Uint8List(salt.length + 4)
        ..setAll(0, salt)
        ..[salt.length] = (block >> 24) & 0xff
        ..[salt.length + 1] = (block >> 16) & 0xff
        ..[salt.length + 2] = (block >> 8) & 0xff
        ..[salt.length + 3] = block & 0xff;

      var u = Uint8List.fromList(hmac.convert(blockInput).bytes);
      final t = Uint8List.fromList(u);

      for (var i = 1; i < iterations; i++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (var j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }
      result.add(t);
    }

    return Uint8List.fromList(result.toBytes().sublist(0, keyLength));
  }

  String hashPassword(String password) {
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => _random.nextInt(256)),
    );
    final digest = _pbkdf2Sha256(
      utf8.encode(password),
      salt,
      passwordHashIterations,
    );
    return '$_hashAlgorithm\$$passwordHashIterations\$${_b64Encode(salt)}\$${_b64Encode(digest)}';
  }

  bool verifyPassword(String password, String encoded) {
    final parts = encoded.split(r'$');
    if (parts.length != 4 || parts[0] != _hashAlgorithm) {
      return false;
    }
    final rounds = int.tryParse(parts[1]);
    if (rounds == null || rounds <= 0) return false;

    try {
      final salt = _b64Decode(parts[2]);
      final expected = _b64Decode(parts[3]);
      final actual = _pbkdf2Sha256(
        utf8.encode(password),
        salt,
        rounds,
        keyLength: expected.length,
      );
      return constantTimeEquals(actual, expected);
    } on FormatException {
      return false;
    }
  }

  /// Spends comparable time on login attempts for unknown email addresses.
  void burnPasswordCheck(String password) {
    verifyPassword(password, _dummyHash);
  }

  String _sign(String message) {
    final hmac = Hmac(sha256, _tokenSecret);
    return _b64Encode(hmac.convert(utf8.encode(message)).bytes);
  }

  /// Creates an HS256 JWT identifying [userId].
  String createAccessToken(
    int userId, {
    int? expiresInSeconds,
    DateTime? now,
  }) {
    final lifetime = expiresInSeconds ?? accessTokenExpireMinutes * 60;
    final issuedAt =
        ((now ?? DateTime.now().toUtc()).millisecondsSinceEpoch ~/ 1000);
    final header = _b64Encode(
      utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})),
    );
    final payload = _b64Encode(
      utf8.encode(
        jsonEncode({
          'sub': '$userId',
          'iat': issuedAt,
          'exp': issuedAt + lifetime,
        }),
      ),
    );
    final signingInput = '$header.$payload';
    return '$signingInput.${_sign(signingInput)}';
  }

  /// Validates an HS256 JWT and returns the user id it was issued for.
  int decodeAccessToken(String token, {DateTime? now}) {
    final parts = token.split('.');
    if (parts.length != 3) {
      throw const InvalidTokenError('malformed');
    }
    final header = parts[0];
    final payload = parts[1];
    final signature = parts[2];

    final expectedSig = _sign('$header.$payload');
    if (!constantTimeEquals(utf8.encode(signature), utf8.encode(expectedSig))) {
      throw const InvalidTokenError('signature');
    }

    final Object? headerData;
    final Object? payloadData;
    try {
      headerData = jsonDecode(utf8.decode(_b64Decode(header)));
      payloadData = jsonDecode(utf8.decode(_b64Decode(payload)));
    } on FormatException {
      throw const InvalidTokenError('malformed');
    }

    if (headerData is! Map || headerData['alg'] != 'HS256') {
      throw const InvalidTokenError('algorithm');
    }
    if (payloadData is! Map) {
      throw const InvalidTokenError('malformed');
    }

    final expiresAt = payloadData['exp'];
    final currentSeconds =
        ((now ?? DateTime.now().toUtc()).millisecondsSinceEpoch ~/ 1000);
    if (expiresAt is! int || expiresAt <= currentSeconds) {
      throw const InvalidTokenError('expired');
    }

    final subject = payloadData['sub'];
    if (subject is! String) {
      throw const InvalidTokenError('subject');
    }
    final userId = int.tryParse(subject);
    if (userId == null || userId < 0 || '$userId' != subject) {
      throw const InvalidTokenError('subject');
    }
    return userId;
  }
}
