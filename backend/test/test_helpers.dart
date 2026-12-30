import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' show Image, encodeJpg;
import 'package:intelliscreen_backend/intelliscreen_backend.dart';
import 'package:intelliscreen_backend/src/core/content.dart';
import 'package:shelf/shelf.dart';

const String apiPrefix = BackendConfig.apiV1Prefix;

class TestApp {
  final InMemoryDatabaseStore db;
  final SecurityService security;
  final Directory recordingsDir;
  ScreeningModelAdapter? adapter;
  late final Handler handler;

  TestApp({
    this.adapter,
    RecordingStorage? storage,
    GoogleTokenVerifier? verifyGoogle,
    Transcriber? transcribe,
  })  : db = InMemoryDatabaseStore(),
        recordingsDir = Directory.systemTemp
            .createTempSync('intelliscreen-test-recordings-'),
        security = SecurityService(
          tokenSecret: utf8.encode('test-secret-for-unit-tests'),
          passwordHashIterations: 1000,
        ) {
    handler = buildApiHandler(
      db: db,
      security: security,
      adapterProvider: () => adapter,
      recordingStorage: storage ?? DiskRecordingStorage(recordingsDir),
      verifyGoogle: verifyGoogle,
      transcribe: transcribe,
    );
  }

  /// An app whose recordings go to [storage] instead of a temp folder.
  factory TestApp.withStorage(RecordingStorage storage) =>
      TestApp(storage: storage);

  Future<void> init() => db.initDb();

  Future<void> dispose() async {
    if (await recordingsDir.exists()) {
      await recordingsDir.delete(recursive: true);
    }
  }

  Future<Response> send(
    String method,
    String path, {
    Object? jsonBody,
    List<int>? rawBody,
    Map<String, String>? headers,
    Map<String, String>? query,
  }) {
    var uri = Uri.parse('http://localhost$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }
    final mergedHeaders = <String, String>{
      ...?headers,
      if (jsonBody != null) 'content-type': 'application/json',
    };
    final request = Request(
      method,
      uri,
      headers: mergedHeaders,
      body: rawBody ?? (jsonBody == null ? null : jsonEncode(jsonBody)),
    );
    return Future.value(handler(request));
  }
}

Future<Map<String, dynamic>> readJsonBody(Response response) async {
  return Map<String, dynamic>.from(
    jsonDecode(await response.readAsString()) as Map,
  );
}

Future<List<dynamic>> readJsonList(Response response) async {
  return List<dynamic>.from(jsonDecode(await response.readAsString()) as List);
}

Future<Map<String, dynamic>> registerUser(
  TestApp app, {
  String email = 'user@example.com',
  String password = 'safePassword123',
  String role = 'parent',
  String fullName = 'Test Assessor',
}) async {
  final response = await app.send(
    'POST',
    '$apiPrefix/auth/register',
    jsonBody: {
      'full_name': fullName,
      'email': email,
      'password': password,
      'role': role,
    },
  );
  if (response.statusCode != 201) {
    throw StateError(
      'registerUser failed (${response.statusCode}): ${await response.readAsString()}',
    );
  }
  return readJsonBody(response);
}

Future<Map<String, String>> authHeadersFor(
  TestApp app, {
  String email = 'user@example.com',
}) async {
  final auth = await registerUser(app, email: email);
  return {'authorization': 'Bearer ${auth['access_token']}'};
}

Future<int> demoChildId(
  TestApp app,
  Map<String, String> headers, [
  String code = 'demo-1',
]) async {
  final response =
      await app.send('GET', '$apiPrefix/children/', headers: headers);
  final list = await readJsonList(response);
  final match = list
      .cast<Map<String, dynamic>>()
      .firstWhere((c) => c['participant_code'] == code);
  return match['id'] as int;
}

Future<Map<String, dynamic>> startAssessment(
  TestApp app,
  Map<String, String> headers,
  int childId, [
  String ageGroup = '5-7',
]) async {
  final response = await app.send(
    'POST',
    '$apiPrefix/assessments/',
    jsonBody: {'child_id': childId, 'age_group': ageGroup},
    headers: headers,
  );
  if (response.statusCode != 200 && response.statusCode != 201) {
    throw StateError(
      'startAssessment failed (${response.statusCode}): ${await response.readAsString()}',
    );
  }
  return readJsonBody(response);
}

/// Gives a new assessor account access to a parent's child through an
/// invitation link, and returns the assessor's headers.
Future<Map<String, String>> inviteAssessor(
  TestApp app,
  Map<String, String> parent,
  int childId, {
  String email = 'assessor@example.com',
}) async {
  final invite = await readJsonBody(
    await app.send(
      'POST',
      '$apiPrefix/children/$childId/invites',
      headers: parent,
    ),
  );
  final auth = await registerUser(app, email: email, role: 'assessor');
  final headers = {'authorization': 'Bearer ${auth['access_token']}'};
  final accepted = await app.send(
    'POST',
    '$apiPrefix/invites/accept',
    jsonBody: {'code': invite['code']},
    headers: headers,
  );
  if (accepted.statusCode != 200) {
    throw StateError('inviteAssessor failed (${accepted.statusCode})');
  }
  return headers;
}

/// A silent 16-bit mono PCM WAV file.
Uint8List wavBytes([double seconds = 0.5, int rate = 16000]) {
  final frames = (seconds * rate).toInt();
  final dataSize = frames * 2;
  final bytes = ByteData(44 + dataSize);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataSize, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little); // PCM
  bytes.setUint16(22, 1, Endian.little); // mono
  bytes.setUint32(24, rate, Endian.little);
  bytes.setUint32(28, rate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  bytes.setUint32(40, dataSize, Endian.little);
  return bytes.buffer.asUint8List();
}

Future<Response> _uploadFile(
  TestApp app,
  Map<String, String> headers,
  String path,
  List<int> data,
) {
  const boundary = 'intelliscreen-test-boundary';
  final body = BytesBuilder()
    ..add(utf8.encode(
      '--$boundary\r\n'
      'content-disposition: form-data; name="file"; filename="upload"\r\n'
      'content-type: application/octet-stream\r\n\r\n',
    ))
    ..add(data)
    ..add(utf8.encode('\r\n--$boundary--\r\n'));
  return app.send(
    'PUT',
    '$apiPrefix/assessments/$path',
    rawBody: body.takeBytes(),
    headers: {
      ...headers,
      'content-type': 'multipart/form-data; boundary=$boundary',
    },
  );
}

Future<Response> uploadRecording(
  TestApp app,
  Map<String, String> headers,
  int assessmentId,
  String key, [
  List<int>? data,
]) =>
    _uploadFile(
        app, headers, '$assessmentId/recordings/$key', data ?? wavBytes());

Future<Response> uploadPhoto(
  TestApp app,
  Map<String, String> headers,
  int assessmentId,
  String itemId,
) =>
    _uploadFile(app, headers, '$assessmentId/photos/$itemId',
        encodeJpg(Image(width: 8, height: 8)));

/// Record everything a module needs before it can be completed.
Future<void> recordModuleData(
  TestApp app,
  Map<String, String> headers,
  int assessmentId,
  String key, [
  String ageGroup = '5-7',
  String session = session1,
]) async {
  final url = '$apiPrefix/assessments/$assessmentId/responses';
  Future<void> expectOk(Future<Response> pending) async {
    final response = await pending;
    if (response.statusCode != 200) {
      throw StateError(
        'recordModuleData failed (${response.statusCode}): ${await response.readAsString()}',
      );
    }
  }

  if (key == 'phonological') {
    for (final itemId in phonologicalItems(ageGroup, session).keys) {
      await expectOk(app.send(
        'PUT',
        '$url/$itemId',
        jsonBody: {'mark': 'not_attempted'},
        headers: headers,
      ));
    }
  }
  if (key == 'memory') {
    for (final entry in memoryTrials(ageGroup, session).entries) {
      await expectOk(app.send(
        'PUT',
        '$url/${entry.key}',
        jsonBody: {'response': entry.value},
        headers: headers,
      ));
    }
  }
  for (final entry in timedItemIds(ageGroup, session).entries) {
    if (entry.value == key) {
      await expectOk(app.send(
        'PUT',
        '$url/${entry.key}',
        jsonBody: {'duration_ms': 1500},
        headers: headers,
      ));
      if (key == 'handwriting') {
        await expectOk(uploadPhoto(app, headers, assessmentId, entry.key));
      }
    }
  }
  if (recordedActivities.contains(key)) {
    await expectOk(uploadRecording(app, headers, assessmentId, key));
  }
}

Future<void> completeAllActivities(
  TestApp app,
  Map<String, String> headers,
  int assessmentId, [
  String ageGroup = '5-7',
  String session = session1,
]) async {
  for (final key in screeningActivityKeys) {
    await recordModuleData(
        app, headers, assessmentId, key, ageGroup, session);
    final response = await app.send(
      'PUT',
      '$apiPrefix/assessments/$assessmentId/activities/$key',
      jsonBody: {'status': 'completed'},
      headers: headers,
    );
    if (response.statusCode != 200) {
      throw StateError(
        'completing $key failed (${response.statusCode}): ${await response.readAsString()}',
      );
    }
  }
}

Future<int> completeAssessment(
  TestApp app,
  Map<String, String> headers,
  int childId,
) async {
  final assessment = await startAssessment(app, headers, childId);
  final assessmentId = assessment['id'] as int;
  await completeAllActivities(app, headers, assessmentId);
  await app.send(
    'PATCH',
    '$apiPrefix/assessments/$assessmentId/status',
    jsonBody: {'status': 'completed'},
    headers: headers,
  );
  return assessmentId;
}
