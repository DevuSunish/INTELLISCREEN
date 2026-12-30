import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/services/child_api_service.dart';
import 'package:frontend/services/offline_outbox.dart';
import 'package:frontend/state/assessment_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonResponse(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

final Map<String, dynamic> _content = {
  'age_group': '5-7',
  'session': 'S01',
  'handwriting': {
    'intro_script': 'i',
    'copy': {'id': 'HW_5-7_S01_COPY', 'script': 's', 'text': 't'},
    'dictation': {'id': 'HW_5-7_S01_DICT', 'script': 's', 'text': 't'},
  },
  'reading': {'id': 'R_5-7_S01', 'script': 's', 'title': 't', 'passage': 'p'},
  'phonological': {
    'sections': [
      {
        'title': 'Beginning Sound',
        'items': [
          {
            'id': 'PA_5-7_S01_Q4',
            'number': 4,
            'type': 'open',
            'question': 'q',
            'expected': '/s/',
          },
        ],
      },
    ],
  },
  'ran': {
    'id': 'RAN_5-7_S01_OBJECTS_5x3_V2',
    'script': 's',
    'go_script': 'g',
    'rows': [],
  },
  'memory': {'condition': 'FORWARD', 'script': 's', 'levels': []},
};

void main() {
  late List<http.Request> requests;
  late Completer<http.Response> pendingSave;
  late OfflineOutbox outbox;
  var offline = false;

  setUp(() {
    requests = [];
    offline = false;
    outbox = OfflineOutbox(
      directory: Directory.systemTemp.createTempSync('outbox-test-'),
    );
  });

  /// A backend whose item saves wait until the test completes [pendingSave].
  AssessmentController controller() {
    final session = AuthSession()
      ..signIn('t', const AuthUser(id: 1, email: 'a@b.co', role: 'parent'));
    final client = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      session: session,
      httpClient: MockClient((request) {
        if (offline) throw http.ClientException('no internet');
        requests.add(request);
        final path = request.url.path;
        if (path.endsWith('/content'))
          return Future.value(jsonResponse(_content));
        if (path.endsWith('/responses') ||
            path.endsWith('/recordings') ||
            path.endsWith('/photos')) {
          return Future.value(jsonResponse([]));
        }
        if (path.contains('/responses/')) return pendingSave.future;
        if (path.contains('/photos/')) {
          return Future.value(
            request.method == 'DELETE'
                ? http.Response('', 204)
                : jsonResponse({'item_id': 'HW', 'updated_at': 'now'}),
          );
        }
        if (path.contains('/activities/')) {
          return Future.value(
            jsonResponse({
              'id': 1,
              'assessment_id': 11,
              'activity_key': 'phonological',
              'status': 'completed',
            }),
          );
        }
        return Future.value(
          jsonResponse({
            'id': 11,
            'child_id': 42,
            'assessment_type': 'screening',
            'status': 'in_progress',
            'age_group': '5-7',
            'session': 'S01',
            'created_at': '2026-10-27T10:00:00Z',
            'activities': [],
          }, 201),
        );
      }),
    );
    return AssessmentController(
      child: const ChildRecord(
        backendId: 42,
        participantCode: 'P-1',
        name: 'P-1',
        grade: 'g',
        gender: 'x',
      ),
      api: ChildApiService(client: client),
      outbox: outbox,
    );
  }

  Map<String, dynamic> savedBody(String mark) => {
    'id': 1,
    'assessment_id': 11,
    'activity_key': 'phonological',
    'item_id': 'PA_5-7_S01_Q4',
    'mark': mark,
  };

  test(
    'an answer shows at once and is confirmed by the backend later',
    () async {
      final c = controller();
      await c.start('5-7');
      pendingSave = Completer();

      final save = c.saveAnswer('PA_5-7_S01_Q4', mark: ItemMark.correct);
      expect(c.responseFor('PA_5-7_S01_Q4')?.mark, ItemMark.correct);
      expect(c.savingAnswers, isTrue);
      expect(
        c.busy,
        isFalse,
        reason: 'marking other items must not be blocked',
      );

      pendingSave.complete(jsonResponse(savedBody('correct')));
      await save;
      expect(c.savingAnswers, isFalse);
      expect(c.responseFor('PA_5-7_S01_Q4')?.mark, ItemMark.correct);
    },
  );

  test('a failed save reverts the item and reports the error', () async {
    final c = controller();
    await c.start('5-7');
    pendingSave = Completer();

    final save = c.saveAnswer('PA_5-7_S01_Q4', mark: ItemMark.incorrect);
    pendingSave.complete(jsonResponse({'detail': 'Server error'}, 500));
    await expectLater(save, throwsA(isA<ApiException>()));
    expect(c.responseFor('PA_5-7_S01_Q4'), isNull);
    expect(c.savingAnswers, isFalse);
  });

  test('completing a module waits for answers still being saved', () async {
    final c = controller();
    await c.start('5-7');
    pendingSave = Completer();

    unawaited(c.saveAnswer('PA_5-7_S01_Q4', mark: ItemMark.notAttempted));
    final complete = c.setActivityStatus(
      'phonological',
      ActivityStatus.completed,
    );
    await Future<void>.delayed(Duration.zero);
    expect(requests.where((r) => r.url.path.contains('/activities/')), isEmpty);

    pendingSave.complete(jsonResponse(savedBody('not_attempted')));
    await complete;
    final order = requests
        .map((r) => r.url.path)
        .where((p) => p.contains('/responses/') || p.contains('/activities/'));
    expect(order, [
      '/api/v1/assessments/11/responses/PA_5-7_S01_Q4',
      '/api/v1/assessments/11/activities/phonological',
    ]);
  });

  test('answers made offline wait on the tablet and upload later', () async {
    final c = controller();
    await c.start('5-7');

    offline = true;
    await c.saveAnswer('PA_5-7_S01_Q4', mark: ItemMark.correct);
    expect(
      c.responseFor('PA_5-7_S01_Q4')?.mark,
      ItemMark.correct,
      reason: 'still shown',
    );
    expect(outbox.pending.value, 1);

    // Finishing a module needs everything uploaded first.
    await expectLater(
      c.setActivityStatus('phonological', ActivityStatus.completed),
      throwsA(isA<ApiException>()),
    );

    offline = false;
    pendingSave = Completer()..complete(jsonResponse(savedBody('correct')));
    await c.setActivityStatus('phonological', ActivityStatus.completed);
    expect(outbox.pending.value, 0);
    expect(
      requests.any((r) => r.url.path.endsWith('/responses/PA_5-7_S01_Q4')),
      isTrue,
    );
  });

  test('an answer changed offline replaces the earlier one', () async {
    final c = controller();
    await c.start('5-7');
    offline = true;
    const id = 'MEM_5-7_S01_L1_T1';
    await c.saveAnswer(id, activityKey: 'memory', response: '47');
    await c.saveAnswer(id, activityKey: 'memory', mark: ItemMark.notAttempted);
    expect(c.statusOf('memory'), ActivityStatus.inProgress);
    expect(outbox.pending.value, 1);

    offline = false;
    pendingSave = Completer()..complete(jsonResponse(savedBody('correct')));
    await c.setActivityStatus('memory', ActivityStatus.completed);
    final sent = requests.lastWhere((r) => r.url.path.endsWith(id));
    expect(jsonDecode(sent.body), {'mark': 'not_attempted'});
  });

  test('photos taken offline can be deleted, retaken and uploaded', () async {
    final folder = Directory.systemTemp.createTempSync('photo-');
    String photo(int byte) =>
        (File('${folder.path}/$byte.jpg')..writeAsBytesSync([byte])).path;
    Iterable<String> sent() => requests
        .where((r) => r.url.path.contains('/photos/'))
        .map((r) => r.method);
    final c = controller();
    await c.start('5-7');

    offline = true;
    await c.savePhoto('HW', photo(1));
    expect(await c.loadPhoto('HW'), [1]);
    expect(c.photoWaiting('HW'), isTrue);
    await c.deletePhoto('HW');
    expect(c.photoVersion('HW'), isNull);
    expect(outbox.pending.value, 0);

    await c.savePhoto('HW', photo(2));
    await c.savePhoto('HW', photo(3));
    expect(outbox.pending.value, 1, reason: 'only the newest is kept');
    expect(await c.loadPhoto('HW'), [3]);

    offline = false;
    await c.setActivityStatus('handwriting', ActivityStatus.completed);
    expect(sent(), ['PUT']);
    expect(c.photoWaiting('HW'), isFalse);
    expect(c.photoVersion('HW'), isNotNull);

    // Once uploaded, deleting needs the server; a failure is reported.
    offline = true;
    await expectLater(c.deletePhoto('HW'), throwsA(isA<ApiException>()));
    expect(c.photoVersion('HW'), isNotNull);
    offline = false;
    await c.deletePhoto('HW');
    expect(sent(), ['PUT', 'DELETE']);
    expect(c.photoVersion('HW'), isNull);
  });

  test(
    'a later offline change replaces an earlier one for the same item',
    () async {
      await outbox.addAnswer(assessmentId: 1, itemId: 'a', response: 'x');
      await outbox.addAnswer(
        assessmentId: 1,
        itemId: 'a',
        mark: ItemMark.incorrect,
      );
      await outbox.addAnswer(assessmentId: 1, itemId: 'b', response: 'y');
      expect(outbox.pending.value, 2);
      // A new OfflineOutbox on the same folder finds the saved changes.
      final again = OfflineOutbox(
        directory: Directory(
          outbox.pending.value > 0 ? (await _dirOf(outbox)) : '.',
        ),
      );
      await again.restore();
      expect(again.pending.value, 2);
    },
  );
}

Future<String> _dirOf(OfflineOutbox box) async =>
    (await box.directoryForTest()).path;
