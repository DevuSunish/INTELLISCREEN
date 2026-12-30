// Turning the reading recording into words.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:intelliscreen_backend/intelliscreen_backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'test_helpers.dart';

void main() {
  group('Route', () {
    late TestApp app;
    late Map<String, String> parent;
    late Map<String, String> assessor;
    late int childId;
    late int id;
    late List<Uint8List> sent;
    late Future<List<HeardWord>> Function() answer;

    Future<Response> words(Map<String, String> headers) => app.send(
          'POST',
          '$apiPrefix/assessments/$id/recordings/reading/words',
          jsonBody: const <String, Object>{},
          headers: headers,
        );

    Future<Object?> savedWords() async => ((await readJsonList(await app.send(
            'GET', '$apiPrefix/assessments/$id/recordings',
            headers: parent)))
        .single as Map)['transcript'];

    Future<void> consent(bool given) => app.send(
          'PUT',
          '$apiPrefix/children/$childId/consent',
          jsonBody: {'transcript_consent': given},
          headers: parent,
        );

    Future<void> build({bool configured = true}) async {
      sent = [];
      answer = () async => [
            (word: 'the', confidence: 0.99),
            (word: 'um', confidence: 0.4),
          ];
      app = TestApp(
        transcribe: configured
            ? (wav) {
                sent.add(wav);
                return answer();
              }
            : null,
      );
      await app.init();
      addTearDown(app.dispose);
      parent = await authHeadersFor(app);
      final child = await readJsonBody(await app.send(
        'POST',
        '$apiPrefix/children/',
        jsonBody: {
          'participant_code': 'words-1',
          'audio_consent': true,
          'transcript_consent': true,
        },
        headers: parent,
      ));
      expect(child['transcript_consent_at'], isNotNull);
      childId = child['id'] as int;
      assessor = await inviteAssessor(app, parent, childId);
      id = (await startAssessment(app, assessor, childId))['id'] as int;
    }

    test('sends the recording once and keeps the words', () async {
      await build();
      expect((await words(assessor)).statusCode, 404);
      final wav = wavBytes(0.25);
      await uploadRecording(app, assessor, id, 'reading', wav);
      expect(await savedWords(), isNull);

      final expected = [
        {'word': 'the', 'confidence': 0.99},
        {'word': 'um', 'confidence': 0.4},
      ];
      final response = await words(assessor);
      expect(response.statusCode, 200);
      expect((await readJsonBody(response))['transcript'], expected);
      expect(sent.single, wav);

      // The parent sees the same words, without using the service again.
      expect((await words(parent)).statusCode, 200);
      expect(await savedWords(), expected);
      expect(sent, hasLength(1));

      // Recording again clears them.
      await uploadRecording(app, assessor, id, 'reading');
      expect(await savedWords(), isNull);
    });

    test('needs its own consent, and access to the child', () async {
      await build();
      await uploadRecording(app, assessor, id, 'reading');
      final stranger = await authHeadersFor(app, email: 'other@example.com');
      expect((await words(stranger)).statusCode, 404);
      await consent(false);
      expect((await words(assessor)).statusCode, 403);
      expect(sent, isEmpty);
      await consent(true);
      expect((await words(assessor)).statusCode, 200);
    });

    test('words of a replaced recording are not saved', () async {
      await build();
      await uploadRecording(app, assessor, id, 'reading');
      answer = () async {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await uploadRecording(app, assessor, id, 'reading');
        return [(word: 'old', confidence: 1)];
      };
      expect((await words(assessor)).statusCode, 409);
      expect(await savedWords(), isNull);
    });

    test('says so when it fails or is not set up', () async {
      await build();
      await uploadRecording(app, assessor, id, 'reading');
      answer = () => throw const SpeechToTextException('No credit left');
      final failed = await words(assessor);
      expect(failed.statusCode, 502);
      expect(await failed.readAsString(), contains('No credit left'));

      await build(configured: false);
      await uploadRecording(app, assessor, id, 'reading');
      expect((await words(assessor)).statusCode, 503);
    });
  });

  group('Deepgram', () {
    late HttpServer server;
    late HttpRequest request;
    late List<int> body;
    var status = 200;
    var reply = '';

    setUp(() async {
      status = 200;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        request = r;
        body = await r.fold<List<int>>([], (all, chunk) => all..addAll(chunk));
        r.response
          ..statusCode = status
          ..write(reply);
        await r.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    Future<List<HeardWord>> send() => deepgramTranscriber(
          'secret-key',
          endpoint: 'http://127.0.0.1:${server.port}/v1/listen',
        )(wavBytes(0.1));

    test('sends the WAV, opted out of training, and reads the words', () async {
      reply = jsonEncode({
        'results': {
          'channels': [
            {
              'alternatives': [
                {
                  'transcript': 'the park',
                  'words': [
                    {'word': 'the', 'start': 0, 'end': 1, 'confidence': 1},
                    {'word': 'park', 'start': 1, 'end': 2, 'confidence': 0.5},
                  ],
                },
              ],
            },
          ],
        },
      });
      expect(await send(), [
        (word: 'the', confidence: 1.0),
        (word: 'park', confidence: 0.5),
      ]);
      expect(request.method, 'POST');
      expect(request.uri.queryParameters, {
        'model': 'nova-3',
        'language': 'en-IN',
        'filler_words': 'true',
        'mip_opt_out': 'true',
      });
      expect(request.headers.value('authorization'), 'Token secret-key');
      expect(request.headers.value('content-type'), 'audio/wav');
      expect(body, wavBytes(0.1));
    });

    test('explains failures and never shows the key', () async {
      reply = '{}';
      for (final (code, text) in [
        (200, 'try again'),
        (401, 'DEEPGRAM_API_KEY'),
        (402, 'credit'),
        (500, 'code 500'),
      ]) {
        status = code;
        await expectLater(
          send(),
          throwsA(isA<SpeechToTextException>()
              .having((e) => e.message, 'message', contains(text))
              .having((e) => '$e', 'text', isNot(contains('secret-key')))),
        );
      }
    });
  });
}
