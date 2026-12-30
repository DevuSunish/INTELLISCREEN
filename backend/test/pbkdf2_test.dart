import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:intelliscreen_backend/src/core/pbkdf2.dart';
import 'package:test/test.dart';

/// The plain definition, as used before the faster version.
List<int> _plain(List<int> password, List<int> salt, int iterations) {
  final hmac = Hmac(sha256, password);
  var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
  final result = Uint8List.fromList(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < 32; j++) {
      result[j] ^= u[j];
    }
  }
  return result;
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('gives the published values', () {
    for (final (iterations, expected) in [
      (1, '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b'),
      (2, 'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43'),
      (
        4096,
        'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a'
      ),
    ]) {
      final key = pbkdf2Sha256(
          utf8.encode('password'), utf8.encode('salt'), iterations);
      expect(_hex(key), expected);
    }
  });

  test('gives the same as the plain definition for any input', () {
    final random = Random(3);
    List<int> bytes(int n) => [for (var i = 0; i < n; i++) random.nextInt(256)];
    for (final length in [0, 1, 8, 55, 63, 64, 65, 128, 200]) {
      for (final iterations in [1, 2, 37]) {
        final password = bytes(length);
        final salt = bytes(16);
        expect(
          pbkdf2Sha256(password, salt, iterations),
          _plain(password, salt, iterations),
          reason: '$length bytes, $iterations times',
        );
      }
    }
  });
}
