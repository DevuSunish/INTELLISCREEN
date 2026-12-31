import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256 with a 32-byte key.
///
/// The same result as repeating `Hmac(sha256, password)`, but several times
/// faster: the two key blocks are hashed once, and the repeated step works on
/// 32-bit words without creating objects. test/pbkdf2_test.dart compares it
/// with package:crypto and with published test values.
Uint8List pbkdf2Sha256(List<int> password, List<int> salt, int iterations) {
  final key = Uint8List(64)
    ..setAll(
        0, password.length > 64 ? sha256.convert(password).bytes : password);
  final w = Uint32List(64);
  Uint32List keyState(int pad) {
    for (var i = 0; i < 16; i++) {
      w[i] = 0;
      for (var j = 0; j < 4; j++) {
        w[i] = (w[i] << 8) | (key[i * 4 + j] ^ pad);
      }
    }
    final state = Uint32List(8);
    _compress(_initial, w, state);
    return state;
  }

  final inner = keyState(0x36);
  final outer = keyState(0x5c);

  // The first round has a message of any length, so package:crypto does it.
  final first = Hmac(sha256, password).convert([...salt, 0, 0, 0, 1]).bytes;
  final u = Uint32List(8);
  final view = ByteData.sublistView(Uint8List.fromList(first));
  for (var i = 0; i < 8; i++) {
    u[i] = view.getUint32(i * 4);
  }
  final result = Uint32List.fromList(u);

  // Hashes the 32 bytes in [u] after a 64-byte key block, into [u].
  void step(Uint32List state) {
    for (var i = 0; i < 8; i++) {
      w[i] = u[i];
    }
    w[8] = 0x80000000;
    for (var i = 9; i < 15; i++) {
      w[i] = 0;
    }
    w[15] = 96 * 8;
    _compress(state, w, u);
  }

  for (var n = 1; n < iterations; n++) {
    step(inner);
    step(outer);
    for (var i = 0; i < 8; i++) {
      result[i] ^= u[i];
    }
  }

  final bytes = ByteData(32);
  for (var i = 0; i < 8; i++) {
    bytes.setUint32(i * 4, result[i]);
  }
  return bytes.buffer.asUint8List();
}

/// One SHA-256 block: [state] and the first 16 words of [w] give [out].
void _compress(Uint32List state, Uint32List w, Uint32List out) {
  for (var i = 16; i < 64; i++) {
    final x = w[i - 15];
    final y = w[i - 2];
    // A word written twice side by side turns a rotation into one shift.
    final xx = x | (x << 32);
    final yy = y | (y << 32);
    w[i] = w[i - 16] +
        w[i - 7] +
        (((xx >>> 7) ^ (xx >>> 18) ^ (x >>> 3)) & 0xffffffff) +
        (((yy >>> 17) ^ (yy >>> 19) ^ (y >>> 10)) & 0xffffffff);
  }
  var a = state[0], b = state[1], c = state[2], d = state[3];
  var e = state[4], f = state[5], g = state[6], h = state[7];
  for (var i = 0; i < 64; i++) {
    final ee = e | (e << 32);
    final aa = a | (a << 32);
    final t1 = h +
        (((ee >>> 6) ^ (ee >>> 11) ^ (ee >>> 25)) & 0xffffffff) +
        (g ^ (e & (f ^ g))) +
        _k[i] +
        w[i];
    final t2 = (((aa >>> 2) ^ (aa >>> 13) ^ (aa >>> 22)) & 0xffffffff) +
        ((a & b) | (c & (a | b)));
    h = g;
    g = f;
    f = e;
    e = (d + t1) & 0xffffffff;
    d = c;
    c = b;
    b = a;
    a = (t1 + t2) & 0xffffffff;
  }
  out[0] = state[0] + a;
  out[1] = state[1] + b;
  out[2] = state[2] + c;
  out[3] = state[3] + d;
  out[4] = state[4] + e;
  out[5] = state[5] + f;
  out[6] = state[6] + g;
  out[7] = state[7] + h;
}

final _initial = Uint32List.fromList(const [
  0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, //
  0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
]);

final _k = Uint32List.fromList(const [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, //
  0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
  0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
  0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
  0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
  0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]);
