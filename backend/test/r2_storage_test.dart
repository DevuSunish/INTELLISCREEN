// R2RecordingStorage against a local fake of the S3 API.
import 'dart:io';

import 'package:intelliscreen_backend/intelliscreen_backend.dart';
import 'package:test/test.dart';

import 'test_helpers.dart';

void main() {
  late HttpServer server;
  late Map<String, List<int>> objects;
  late List<HttpRequest> requests;
  late R2RecordingStorage storage;
  var failUploads = false;

  setUp(() async {
    objects = {};
    requests = [];
    failUploads = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request);
      final key = Uri.decodeFull(request.uri.path);
      final auth = request.headers.value('authorization') ?? '';
      if (!auth.startsWith('AWS4-HMAC-SHA256 Credential=key-id/') ||
          request.headers.value('x-amz-date') == null) {
        request.response.statusCode = 403;
      } else if (request.method == 'PUT') {
        final body = await request
            .fold<List<int>>([], (all, chunk) => all..addAll(chunk));
        if (failUploads) {
          request.response.statusCode = 500;
        } else {
          objects[key] = body;
        }
      } else if (request.method == 'GET') {
        final object = objects[key];
        if (object == null) {
          request.response.statusCode = 404;
        } else {
          request.response.add(object);
        }
      } else if (request.method == 'DELETE') {
        objects.remove(key);
        request.response.statusCode = 204;
      }
      await request.response.close();
    });
    storage = R2RecordingStorage(
      accountId: 'acct',
      bucket: 'recordings',
      accessKeyId: 'key-id',
      secretAccessKey: 'secret',
      endpoint: 'http://127.0.0.1:${server.port}',
    );
  });
  tearDown(() => server.close(force: true));

  Future<File> wavFile() async {
    final dir = await Directory.systemTemp.createTemp('r2-test-');
    return File('${dir.path}/a.wav')..writeAsBytesSync(wavBytes(0.25));
  }

  test('uploads a signed, streamed PUT to /<bucket>/<path>', () async {
    final file = await wavFile();
    await storage.save('P 01/assessment_1/P_01_S01_reading.wav', file);
    expect(
        objects.keys, ['/recordings/P 01/assessment_1/P_01_S01_reading.wav']);
    expect(objects.values.single, file.readAsBytesSync());
    final put = requests.single;
    expect(
        put.uri.path, '/recordings/P%2001/assessment_1/P_01_S01_reading.wav');
    expect(put.headers.value('x-amz-content-sha256'), 'UNSIGNED-PAYLOAD');
    expect(
        put.headers.value('authorization'), contains('/auto/s3/aws4_request'));
  });

  test('reads a recording back; a missing one is null', () async {
    final file = await wavFile();
    final bytes = file.readAsBytesSync();
    await storage.save('x/a.wav', file);
    expect(await storage.read('x/a.wav'), bytes);
    expect(await storage.read('x/b.wav'), isNull);
  });

  test('deletes, and a missing object is not an error', () async {
    await storage.save('x/a.wav', await wavFile());
    await storage.delete('x/a.wav');
    expect(objects, isEmpty);
    await storage.delete('x/a.wav');
  });

  test('a failed upload throws, so no database row points at nothing',
      () async {
    failUploads = true;
    expect(
        storage.save('x/a.wav', await wavFile()), throwsA(isA<R2Exception>()));
  });

  test('recordings uploaded through the API end up in R2', () async {
    final app = TestApp(); // disk-backed by default
    final r2App = TestApp.withStorage(storage);
    await r2App.init();
    final headers = await authHeadersFor(r2App);
    final id = (await startAssessment(
        r2App, headers, await demoChildId(r2App, headers)))['id'];
    final res = await uploadRecording(r2App, headers, id as int, 'reading');
    expect(res.statusCode, 200);
    final path = (await readJsonBody(res))['file_path'];
    expect(objects.keys, ['/recordings/$path']);
    await app.dispose();
    await r2App.dispose();
  });
}
