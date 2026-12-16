import 'dart:convert';

import 'package:crypto/crypto.dart';

/// AWS Signature Version 4 for S3-compatible storage such as Cloudflare R2.
///
/// Only what the recording storage needs: a request without a query string.
class SigV4Signer {
  SigV4Signer({
    required this.accessKeyId,
    required this.secretAccessKey,
    this.region = 'auto',
    this.service = 's3',
  });

  final String accessKeyId;
  final String secretAccessKey;
  final String region;
  final String service;

  /// SHA-256 of an empty body.
  static const String emptyPayloadHash =
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';

  /// Sent instead of a body hash when the body is streamed.
  static const String unsignedPayload = 'UNSIGNED-PAYLOAD';

  static String hashHex(List<int> bytes) => sha256.convert(bytes).toString();

  /// Returns [headers] plus `x-amz-date`, `x-amz-content-sha256` and
  /// `authorization`. [headers] must include `host`; every header given is signed.
  Map<String, String> sign({
    required String method,
    required String path,
    required Map<String, String> headers,
    required String payloadHash,
    DateTime? now,
  }) {
    final time = (now ?? DateTime.now()).toUtc();
    final amzDate = _amzDate(time);
    final date = amzDate.substring(0, 8);

    final all = <String, String>{
      for (final e in headers.entries) e.key.toLowerCase(): e.value.trim(),
      'x-amz-date': amzDate,
      'x-amz-content-sha256': payloadHash,
    };
    final names = all.keys.toList()..sort();
    final signedHeaders = names.join(';');
    final canonicalRequest = [
      method.toUpperCase(),
      encodePath(path),
      '', // no query string
      for (final name in names) '$name:${all[name]}',
      '',
      signedHeaders,
      payloadHash,
    ].join('\n');

    final scope = '$date/$region/$service/aws4_request';
    final stringToSign = [
      'AWS4-HMAC-SHA256',
      amzDate,
      scope,
      hashHex(utf8.encode(canonicalRequest)),
    ].join('\n');

    List<int> hmac(List<int> key, String data) =>
        Hmac(sha256, key).convert(utf8.encode(data)).bytes;
    var key = hmac(utf8.encode('AWS4$secretAccessKey'), date);
    key = hmac(key, region);
    key = hmac(key, service);
    key = hmac(key, 'aws4_request');
    final signature =
        Hmac(sha256, key).convert(utf8.encode(stringToSign)).toString();

    return {
      ...all,
      'authorization': 'AWS4-HMAC-SHA256 Credential=$accessKeyId/$scope, '
          'SignedHeaders=$signedHeaders, Signature=$signature',
    };
  }

  /// URI-encodes each path segment as S3 expects (RFC 3986 unreserved kept).
  static String encodePath(String path) =>
      path.split('/').map(_encodeSegment).join('/');

  static String _encodeSegment(String segment) {
    final out = StringBuffer();
    for (final byte in utf8.encode(segment)) {
      final c = String.fromCharCode(byte);
      if (RegExp(r'[A-Za-z0-9\-._~]').hasMatch(c)) {
        out.write(c);
      } else {
        out.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
      }
    }
    return out.toString();
  }

  static String _amzDate(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}T'
        '${two(t.hour)}${two(t.minute)}${two(t.second)}Z';
  }
}
