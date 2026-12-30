import 'dart:io';
import 'dart:typed_data';

import 'sigv4.dart';

/// Where WAV recordings are kept. Paths are relative, with `/` separators,
/// e.g. `P-001/assessment_12_S01_ages-5-7_2026-12-10/P-001_S01_reading.wav`.
abstract interface class RecordingStorage {
  /// Shown in the server's start-up line.
  String get description;

  /// Where uploads are written before [save] takes them.
  Directory get tempDir;

  /// Stores [source] under [relativePath], replacing what was there.
  /// [source] may be moved; the caller deletes it if it still exists.
  Future<void> save(String relativePath, File source);

  /// The recording's bytes, or null if it is missing.
  Future<Uint8List?> read(String relativePath);

  /// Deletes the recording; a missing one is not an error.
  Future<void> delete(String relativePath);
}

/// Recordings in a folder on this machine (laptop, or a server with a disk).
class DiskRecordingStorage implements RecordingStorage {
  DiskRecordingStorage(this.root);

  final Directory root;

  @override
  String get description => 'recordings in ${root.path}';

  @override
  Directory get tempDir => Directory('${root.path}/.uploads');

  File _file(String relativePath) => File('${root.path}/$relativePath');

  @override
  Future<void> save(String relativePath, File source) async {
    final target = _file(relativePath);
    await target.parent.create(recursive: true);
    try {
      await source.rename(target.path);
    } on FileSystemException {
      // A different drive: copy instead of moving.
      await source.copy(target.path);
    }
  }

  @override
  Future<Uint8List?> read(String relativePath) async {
    final file = _file(relativePath);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> delete(String relativePath) async {
    final file = _file(relativePath);
    if (await file.exists()) await file.delete();
  }
}

/// Recordings in a Cloudflare R2 bucket (S3-compatible API).
class R2RecordingStorage implements RecordingStorage {
  R2RecordingStorage({
    required String accountId,
    required this.bucket,
    required String accessKeyId,
    required String secretAccessKey,
    String? endpoint,
    HttpClient? httpClient,
  })  : _endpoint = Uri.parse(
            endpoint ?? 'https://$accountId.r2.cloudflarestorage.com'),
        _signer = SigV4Signer(
          accessKeyId: accessKeyId,
          secretAccessKey: secretAccessKey,
        ),
        _http = httpClient ?? HttpClient();

  final String bucket;
  final Uri _endpoint;
  final SigV4Signer _signer;
  final HttpClient _http;

  @override
  String get description => 'recordings in Cloudflare R2 bucket "$bucket"';

  @override
  Directory get tempDir => Directory.systemTemp;

  Future<HttpClientResponse> _send(
    String method,
    String relativePath, {
    File? body,
  }) async {
    final path = '/$bucket/$relativePath';
    final host = _endpoint.hasPort && !_isDefaultPort(_endpoint)
        ? '${_endpoint.host}:${_endpoint.port}'
        : _endpoint.host;
    final length = body == null ? null : await body.length();
    final headers = _signer.sign(
      method: method,
      path: path,
      headers: {
        'host': host,
        if (length != null) 'content-length': '$length',
        if (body != null) 'content-type': 'audio/wav',
      },
      // The body is streamed, so it is not hashed (R2 accepts this).
      payloadHash: body == null
          ? SigV4Signer.emptyPayloadHash
          : SigV4Signer.unsignedPayload,
    );
    final request = await _http.openUrl(
      method,
      _endpoint.replace(path: SigV4Signer.encodePath(path)),
    );
    // Keep the signed path exactly as signed.
    headers.forEach((name, value) {
      if (name != 'host') {
        request.headers.set(name, value, preserveHeaderCase: true);
      }
    });
    request.headers.host = _endpoint.host;
    if (_endpoint.hasPort) request.headers.port = _endpoint.port;
    if (length != null) request.contentLength = length;
    if (body != null) await request.addStream(body.openRead());
    return request.close();
  }

  static bool _isDefaultPort(Uri uri) =>
      (uri.scheme == 'https' && uri.port == 443) ||
      (uri.scheme == 'http' && uri.port == 80);

  @override
  Future<void> save(String relativePath, File source) async {
    final response = await _send('PUT', relativePath, body: source);
    final text =
        await response.transform(const SystemEncoding().decoder).join();
    if (response.statusCode != 200) {
      throw R2Exception(
          'Upload of $relativePath failed (HTTP ${response.statusCode}): $text');
    }
  }

  @override
  Future<Uint8List?> read(String relativePath) async {
    final response = await _send('GET', relativePath);
    final bytes = BytesBuilder(copy: false);
    await response.forEach(bytes.add);
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw R2Exception(
          'Download of $relativePath failed (HTTP ${response.statusCode})');
    }
    return bytes.takeBytes();
  }

  @override
  Future<void> delete(String relativePath) async {
    final response = await _send('DELETE', relativePath);
    await response.drain<void>();
    if (response.statusCode != 204 &&
        response.statusCode != 200 &&
        response.statusCode != 404) {
      throw R2Exception(
          'Delete of $relativePath failed (HTTP ${response.statusCode})');
    }
  }
}

class R2Exception implements Exception {
  const R2Exception(this.message);
  final String message;

  @override
  String toString() => 'R2Exception: $message';
}
