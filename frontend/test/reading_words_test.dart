// The words heard in the reading recording, in the assessment and afterwards.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/services/child_api_service.dart';
import 'package:frontend/state/assessment_controller.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:frontend/widgets/reading_words.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const words = [HeardWord('the'), HeardWord('bird', unsure: true)];
  SavedRecording recording({String at = '1', List<HeardWord>? heard}) =>
      SavedRecording(
        activityKey: 'reading',
        sizeBytes: 1,
        updatedAt: at,
        transcript: heard,
      );

  Future<void> show(
    WidgetTester tester,
    SavedRecording recording,
    Future<void> Function() convert, {
    bool allowed = true,
    bool automatic = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ReadingWords(
            recording: recording,
            allowed: allowed,
            automatic: automatic,
            convert: convert,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('converts by itself, shows the words and marks unsure ones', (
    tester,
  ) async {
    var calls = 0;
    final done = Completer<void>();
    Future<void> convert() {
      calls++;
      return done.future;
    }

    await show(tester, recording(), convert);
    expect(calls, 1);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    done.complete();
    await show(tester, recording(heard: words), convert);
    await tester.pumpAndSettle();
    expect(find.text('the'), findsOneWidget);
    expect(find.text('bird ?'), findsOneWidget);
    expect(calls, 1);

    // A new recording is converted again.
    await show(tester, recording(at: '2'), convert);
    expect(calls, 2);
  });

  testWidgets('without consent nothing is sent', (tester) async {
    await show(
      tester,
      recording(),
      () async => fail('must not be sent'),
      allowed: false,
    );
    expect(find.textContaining('has not consented'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('a failure is explained and can be tried again', (tester) async {
    var calls = 0;
    await show(tester, recording(), () async {
      calls++;
      throw const ApiException('Not set up yet', statusCode: 503);
    }, automatic: false);
    expect(calls, 0, reason: 'only on a tap in the finished record');
    await tester.tap(find.text('Show the words'));
    await tester.pumpAndSettle();
    expect(find.text('Not set up yet'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  test('the controller keeps the words the server returns', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.createTempSync('words-').path,
        );
    final requests = <String>[];
    final session = AuthSession()
      ..signIn('t', const AuthUser(id: 1, email: 'a@b.co', role: 'parent'));
    final saved = {
      'activity_key': 'reading',
      'size_bytes': 10,
      'updated_at': '1',
      'transcript': null,
    };
    final client = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      session: session,
      httpClient: MockClient((request) async {
        final path = request.url.path;
        requests.add('${request.method} $path');
        final Object reply;
        if (path.endsWith('/words')) {
          reply = {
            ...saved,
            'transcript': [
              {'word': 'the', 'confidence': 0.95},
              {'word': 'bird', 'confidence': 0.3},
            ],
          };
        } else if (path.endsWith('/content')) {
          reply = jsonDecode(
            File('test/session1_8_10.json').readAsStringSync(),
          );
        } else if (path.endsWith('/recordings')) {
          reply = [saved];
        } else if (request.method == 'POST') {
          reply = {
            'id': 11,
            'child_id': 1,
            'assessment_type': 'screening',
            'status': 'in_progress',
            'age_group': '8-10',
            'session': 'S01',
            'created_at': '2026-12-17T10:00:00Z',
            'activities': <Object>[],
          };
        } else {
          reply = <Object>[];
        }
        return http.Response.bytes(utf8.encode(jsonEncode(reply)), 200);
      }),
    );
    final controller = AssessmentController(
      child: const ChildRecord(
        backendId: 1,
        participantCode: 'P-1',
        name: 'P-1',
        grade: 'g',
        gender: 'x',
      ),
      api: ChildApiService(client: client),
    );
    addTearDown(controller.dispose);
    await controller.start('8-10');
    expect(controller.recordingFor('reading')!.transcript, isNull);
    await controller.transcribeReading();
    final heard = controller.recordingFor('reading')!.transcript!;
    expect(
      [for (final w in heard) (w.word, w.unsure)],
      [('the', false), ('bird', true)],
    );
    expect(
      requests.last,
      'POST /api/v1/assessments/11/recordings/reading/words',
    );
  });
}
