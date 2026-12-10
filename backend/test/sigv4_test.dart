// Checked against the worked examples in AWS's "Signature Calculations for
// the Authorization Header" documentation for Amazon S3.
import 'dart:convert';

import 'package:intelliscreen_backend/src/storage/sigv4.dart';
import 'package:test/test.dart';

void main() {
  final signer = SigV4Signer(
    accessKeyId: 'AKIAIOSFODNN7EXAMPLE',
    secretAccessKey: 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY',
    region: 'us-east-1',
  );
  final now = DateTime.utc(2013, 5, 24);

  String signatureOf(Map<String, String> headers) =>
      RegExp(r'Signature=([0-9a-f]{64})')
          .firstMatch(headers['authorization']!)!
          .group(1)!;

  test('GET object example', () {
    final headers = signer.sign(
      method: 'GET',
      path: '/test.txt',
      headers: {'host': 'examplebucket.s3.amazonaws.com', 'range': 'bytes=0-9'},
      payloadHash: SigV4Signer.emptyPayloadHash,
      now: now,
    );
    expect(signatureOf(headers),
        'f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41');
    expect(
        headers['authorization'],
        startsWith(
            'AWS4-HMAC-SHA256 Credential=AKIAIOSFODNN7EXAMPLE/20130524/us-east-1/s3/aws4_request, '
            'SignedHeaders=host;range;x-amz-content-sha256;x-amz-date, '));
  });

  test('PUT object example (encoded key, signed body)', () {
    final headers = signer.sign(
      method: 'PUT',
      path: r'/test$file.text',
      headers: {
        'host': 'examplebucket.s3.amazonaws.com',
        'date': 'Fri, 24 May 2013 00:00:00 GMT',
        'x-amz-storage-class': 'REDUCED_REDUNDANCY',
      },
      payloadHash: SigV4Signer.hashHex(utf8.encode('Welcome to Amazon S3.')),
      now: now,
    );
    expect(signatureOf(headers),
        '98ad721746da40c64f1a55b78f14c238d841ea1380cd77a1b5971af0ece108bd');
  });

  test('path segments are encoded, slashes kept', () {
    expect(SigV4Signer.encodePath('/bucket/P_01_a/x y+z.wav'),
        '/bucket/P_01_a/x%20y%2Bz.wav');
  });
}
