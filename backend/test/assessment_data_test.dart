// Port of tests/test_assessment_data.py: Session 1 content, item responses,
// skipped modules and WAV recordings.
import 'dart:convert';
import 'dart:io';

import 'package:intelliscreen_backend/src/core/content.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'test_helpers.dart';

const activityKeys = [
  'handwriting',
  'reading',
  'phonological',
  'ran',
  'memory'
];

void main() {
  late TestApp app;
  late Map<String, String> headers;
  late Map<String, String> otherHeaders;

  setUp(() async {
    app = TestApp();
    await app.init();
    headers = await authHeadersFor(app, email: 'one@example.com');
    otherHeaders = await authHeadersFor(app, email: 'two@example.com');
  });
  tearDown(() => app.dispose());

  Future<int> newAssessment([String ageGroup = '5-7']) async =>
      (await startAssessment(
              app, headers, await demoChildId(app, headers), ageGroup))['id']
          as int;

  Future<Response> save(
          int assessmentId, String itemId, Map<String, Object?> body,
          [Map<String, String>? as]) =>
      app.send(
        'PUT',
        '$apiPrefix/assessments/$assessmentId/responses/$itemId',
        jsonBody: body,
        headers: as ?? headers,
      );

  Future<Response> activity(int assessmentId, String key, String status) =>
      app.send(
        'PUT',
        '$apiPrefix/assessments/$assessmentId/activities/$key',
        jsonBody: {'status': status},
        headers: headers,
      );

  Future<Map<String, dynamic>> body(Future<Response> pending) async =>
      readJsonBody(await pending);

  test('content is identical to the Python backend', () async {
    final fixture = jsonDecode(
      await File('test/fixtures_session1.json').readAsString(),
    ) as Map;
    for (final ageGroup in ageGroups) {
      expect(
          jsonDecode(jsonEncode(session1Content(ageGroup))), fixture[ageGroup],
          reason: ageGroup);
    }
  });

  test('assessment stores age group and session', () async {
    final assessment = await startAssessment(
        app, headers, await demoChildId(app, headers), '8-10');
    expect(assessment['age_group'], '8-10');
    expect(assessment['session'], 'S01');
  });

  test('age group is required and validated', () async {
    final childId = await demoChildId(app, headers);
    final url = '$apiPrefix/assessments/';
    expect(
        (await app.send('POST', url,
                jsonBody: {'child_id': childId}, headers: headers))
            .statusCode,
        422);
    expect(
        (await app.send('POST', url,
                jsonBody: {'child_id': childId, 'age_group': '3-4'},
                headers: headers))
            .statusCode,
        422);
  });

  test('open assessment with other age group is not replaced', () async {
    final childId = await demoChildId(app, headers);
    final first = (await startAssessment(app, headers, childId, '5-7'))['id'];
    final conflict = await app.send('POST', '$apiPrefix/assessments/',
        jsonBody: {'child_id': childId, 'age_group': '8-10'}, headers: headers);
    expect(conflict.statusCode, 409);
    expect((await startAssessment(app, headers, childId, '5-7'))['id'], first);
  });

  test('content matches the age group', () async {
    for (final ageGroup in ageGroups) {
      final id = (await startAssessment(app, headers,
          await demoChildId(app, headers, 'demo-1'), ageGroup))['id'];
      final res = await app.send('GET', '$apiPrefix/assessments/$id/content',
          headers: headers);
      expect(res.statusCode, 200);
      final content = await readJsonBody(res);
      expect(content['age_group'], ageGroup);
      expect(content['session'], 'S01');
      expect(content['handwriting']['copy']['id'], 'HW_${ageGroup}_S01_COPY');
      expect(content['reading']['id'], 'R_${ageGroup}_S01');
      await app.send('PATCH', '$apiPrefix/assessments/$id/status',
          jsonBody: {'status': 'cancelled'}, headers: headers);
    }
    final content = await body(app.send(
        'GET', '$apiPrefix/assessments/${await newAssessment()}/content',
        headers: headers));
    expect(content['reading']['passage'],
        'Mia has a little cat. The cat is white and soft. It likes to play with a red ball.');
    final rows = content['ran']['rows'] as List;
    expect(rows.length, 3);
    expect(rows.every((r) => (r as List).length == 5), isTrue);
    expect([
      for (final l in content['memory']['levels'] as List)
        (l['trials'] as List).length
    ], [
      3,
      3,
      2
    ]);
  });

  test('multiple choice is marked automatically', () async {
    final id = await newAssessment();
    final right = await body(
        save(id, 'PA_5-7_S01_Q1', {'response': 'Hat', 'remarks': ' quick '}));
    expect(right['mark'], 'correct');
    expect(right['remarks'], 'quick');

    // The client cannot override the automatic mark; re-saving replaces the answer.
    final wrong = await body(
        save(id, 'PA_5-7_S01_Q1', {'response': 'Sun', 'mark': 'correct'}));
    expect(wrong['mark'], 'incorrect');
    expect(wrong['id'], right['id']);

    expect(
        (await save(id, 'PA_5-7_S01_Q1', {'response': 'Cow'})).statusCode, 422);
    expect((await save(id, 'PA_5-7_S01_Q1', {})).statusCode, 422);
    final skipped =
        await body(save(id, 'PA_5-7_S01_Q1', {'mark': 'not_attempted'}));
    expect(skipped['mark'], 'not_attempted');
    expect(skipped['response'], isNull);
  });

  test('open items take an assessor mark', () async {
    final id = await newAssessment();
    expect((await save(id, 'PA_5-7_S01_Q4', {})).statusCode, 422);
    expect(
        (await save(id, 'PA_5-7_S01_Q4', {'response': 's'})).statusCode, 422);
    expect(
        (await save(id, 'PA_5-7_S01_Q4', {'mark': 'maybe'})).statusCode, 422);
    final saved = await save(id, 'PA_5-7_S01_Q4', {'mark': 'incorrect'});
    expect(saved.statusCode, 200);
    expect((await readJsonBody(saved))['mark'], 'incorrect');
  });

  test('memory: what the child said is typed, not recorded', () async {
    final id = await newAssessment();
    expect(memoryTrials('5-7'), hasLength(8));
    expect(memoryTrials('5-7')['MEM_5-7_S01_L1_T1'], '47');
    expect((await uploadRecording(app, headers, id, 'memory')).statusCode, 422);

    const first = 'MEM_5-7_S01_L1_T1';
    final right = await body(save(id, first, {'response': '4 - 7'}));
    expect((right['response'], right['mark']), ('47', 'correct'));
    expect(right['activity_key'], 'memory');
    // The mark comes from the digits, whatever the client sends.
    final wrong =
        await body(save(id, first, {'response': '74', 'mark': 'correct'}));
    expect((wrong['response'], wrong['mark']), ('74', 'incorrect'));
    for (final bad in [
      {'response': 'four'},
      {'response': '-'},
      {'mark': 'correct'},
      {'response': '47', 'duration_ms': 5},
    ]) {
      expect((await save(id, first, bad)).statusCode, 422, reason: '$bad');
    }
    expect((await save(id, 'MEM_5-7_S01_L9_T1', {'response': '1'})).statusCode,
        404);

    for (final itemId in memoryTrials('5-7').keys.skip(1)) {
      await save(id, itemId, {'mark': 'not_attempted'});
    }
    // A cleared entry is missing again.
    final cleared = await body(save(id, first, {}));
    expect((cleared['response'], cleared['mark']), (null, null));
    expect((await activity(id, 'memory', 'completed')).statusCode, 409);
    await save(id, first, {'response': '47'});
    expect((await activity(id, 'memory', 'completed')).statusCode, 200);
    expect((await save(id, first, {})).statusCode, 409);
  });

  test('items must belong to the assessment', () async {
    final id = await newAssessment('5-7');
    expect((await save(id, 'PA_8-10_S01_Q1', {'response': 'Night'})).statusCode,
        404);
    expect((await save(id, 'HW_5-7_S01_COPY', {'mark': 'correct'})).statusCode,
        422);
    expect((await save(id, 'HW_5-7_S01_COPY', {'duration_ms': 0})).statusCode,
        422);
  });

  test('saving data starts the module', () async {
    final id = await newAssessment();
    await save(id, 'HW_5-7_S01_COPY', {'duration_ms': 42000});
    final activities = await readJsonList(await app.send(
        'GET', '$apiPrefix/assessments/$id/activities',
        headers: headers));
    expect([for (final a in activities) (a['activity_key'], a['status'])],
        [('handwriting', 'in_progress')]);
  });

  test('module cannot complete without its data', () async {
    final id = await newAssessment();
    for (final key in activityKeys) {
      final early = await activity(id, key, 'completed');
      expect(early.statusCode, 409, reason: key);
      expect((await readJsonBody(early))['detail'], contains('Missing'));
    }

    // One unmarked phonological item still blocks completion.
    final items = phonologicalItems('5-7').keys.toList();
    for (final itemId in items.sublist(0, items.length - 1)) {
      await save(id, itemId, {'mark': 'not_attempted'});
    }
    expect((await activity(id, 'phonological', 'completed')).statusCode, 409);
    await save(id, items.last, {'mark': 'correct'});
    expect((await activity(id, 'phonological', 'completed')).statusCode, 200);

    // RAN needs both its timer and its recording.
    final ranTimer =
        timedItemIds('5-7').entries.firstWhere((e) => e.value == 'ran').key;
    await save(id, ranTimer, {'duration_ms': 30000});
    expect((await activity(id, 'ran', 'completed')).statusCode, 409);
    await uploadRecording(app, headers, id, 'ran');
    expect((await activity(id, 'ran', 'completed')).statusCode, 200);
  });

  test('assessment completes with skipped modules', () async {
    final id = await newAssessment();
    await recordModuleData(app, headers, id, 'reading');
    expect((await activity(id, 'reading', 'completed')).statusCode, 200);
    for (final key in ['handwriting', 'phonological', 'ran']) {
      expect((await activity(id, key, 'skipped')).statusCode, 200);
    }

    final url = '$apiPrefix/assessments/$id/status';
    final early = await app.send('PATCH', url,
        jsonBody: {'status': 'completed'}, headers: headers);
    expect(early.statusCode, 409);
    expect((await readJsonBody(early))['detail'], contains('memory'));

    expect((await activity(id, 'memory', 'skipped')).statusCode, 200);
    final done = await app.send('PATCH', url,
        jsonBody: {'status': 'completed'}, headers: headers);
    expect(done.statusCode, 200);
    final statuses = {
      for (final a in (await readJsonBody(done))['activities'] as List)
        a['activity_key']: a['status'],
    };
    expect(statuses, {
      'reading': 'completed',
      'handwriting': 'skipped',
      'phonological': 'skipped',
      'ran': 'skipped',
      'memory': 'skipped',
    });
  });

  test('skipped module rejects data until resumed', () async {
    final id = await newAssessment();
    await activity(id, 'handwriting', 'skipped');
    expect(
        (await save(id, 'HW_5-7_S01_COPY', {'duration_ms': 1000})).statusCode,
        409);
    expect(
        (await uploadRecording(app, headers, id, 'reading')).statusCode, 200);
    await activity(id, 'reading', 'skipped');
    expect(
        (await uploadRecording(app, headers, id, 'reading')).statusCode, 409);
    await activity(id, 'handwriting', 'in_progress');
    expect(
        (await save(id, 'HW_5-7_S01_COPY', {'duration_ms': 1000})).statusCode,
        200);
  });

  test('recording is stored on disk and replaced', () async {
    final id = await newAssessment();
    final first =
        await uploadRecording(app, headers, id, 'reading', wavBytes(1.0));
    expect(first.statusCode, 200);
    final firstBody = await readJsonBody(first);
    expect(firstBody['duration_ms'], 1000);
    final path = File('${app.recordingsDir.path}/${firstBody['file_path']}');
    expect(path.existsSync(), isTrue);

    final second = await readJsonBody(
        await uploadRecording(app, headers, id, 'reading', wavBytes(2.0)));
    expect(second['id'], firstBody['id']);
    expect(second['duration_ms'], 2000);
    expect(path.lengthSync(), second['size_bytes']);

    final listed = await readJsonList(await app.send(
        'GET', '$apiPrefix/assessments/$id/recordings',
        headers: headers));
    expect([for (final r in listed) r['activity_key']], ['reading']);
    // No temporary upload files are left behind.
    expect(
        path.parent.listSync().any((e) => e.path.endsWith('.part')), isFalse);
  });

  test('recordings are organized by child code', () async {
    final child = await readJsonBody(await app.send(
        'POST', '$apiPrefix/children/',
        jsonBody: {
          'participant_code': 'P 01/a',
          'age_years': 9,
          'audio_consent': true
        },
        headers: headers));
    final assessor = await inviteAssessor(app, headers, child['id'] as int);
    final assessment =
        await startAssessment(app, assessor, child['id'] as int, '8-10');
    final id = assessment['id'] as int;
    final date = (assessment['created_at'] as String).substring(0, 10);

    final paths = [
      for (final key in ['reading', 'ran'])
        (await readJsonBody(
            await uploadRecording(app, assessor, id, key)))['file_path'],
    ];
    final folder = 'P_01_a/assessment_${id}_S01_ages-8-10_$date';
    expect(paths, [
      '$folder/P_01_a_S01_reading.wav',
      '$folder/P_01_a_S01_ran.wav',
    ]);
    for (final p in paths) {
      expect(File('${app.recordingsDir.path}/$p').existsSync(), isTrue);
    }

    // A recording stored under the earlier layout is moved on re-recording.
    final old = File('${app.recordingsDir.path}/assessment_$id/reading.wav');
    old.parent.createSync(recursive: true);
    old.writeAsBytesSync(wavBytes());
    app.db.setRecordingPathForTest(id, 'reading', 'assessment_$id/reading.wav');
    final again =
        await readJsonBody(await uploadRecording(app, assessor, id, 'reading'));
    expect(again['file_path'], paths[0]);
    expect(old.existsSync(), isFalse);
  });

  test('invalid recordings are rejected', () async {
    final id = await newAssessment();
    expect(
        (await uploadRecording(
                app, headers, id, 'reading', utf8.encode('not audio')))
            .statusCode,
        422);
    expect((await uploadRecording(app, headers, id, 'phonological')).statusCode,
        422);
    final noFile = await app.send(
        'PUT', '$apiPrefix/assessments/$id/recordings/reading',
        jsonBody: {'file': 'x'}, headers: headers);
    expect(noFile.statusCode, 422);
    expect(
        await readJsonList(await app.send(
            'GET', '$apiPrefix/assessments/$id/recordings',
            headers: headers)),
        isEmpty);
  });

  test('finished assessment is read only', () async {
    final id = await newAssessment();
    await save(id, 'PA_5-7_S01_Q1', {'response': 'Hat'});
    await app.send('PATCH', '$apiPrefix/assessments/$id/status',
        jsonBody: {'status': 'cancelled'}, headers: headers);
    expect(
        (await save(id, 'PA_5-7_S01_Q1', {'response': 'Sun'})).statusCode, 409);
    expect(
        (await uploadRecording(app, headers, id, 'reading')).statusCode, 409);
    final saved = await readJsonList(await app
        .send('GET', '$apiPrefix/assessments/$id/responses', headers: headers));
    expect([for (final r in saved) (r['item_id'], r['response'], r['mark'])],
        [('PA_5-7_S01_Q1', 'Hat', 'correct')]);
  });

  test('assessment data is private to its account', () async {
    final id = await newAssessment();
    final base = '$apiPrefix/assessments/$id';
    for (final path in ['content', 'responses', 'recordings']) {
      expect(
          (await app.send('GET', '$base/$path', headers: otherHeaders))
              .statusCode,
          404);
    }
    expect(
        (await save(id, 'PA_5-7_S01_Q1', {'response': 'Hat'}, otherHeaders))
            .statusCode,
        404);
    expect((await uploadRecording(app, otherHeaders, id, 'reading')).statusCode,
        404);
    expect((await app.send('GET', '$base/responses')).statusCode, 401);
  });

  test('child profile stores gender and grade', () async {
    final created = await app.send('POST', '$apiPrefix/children/',
        jsonBody: {
          'participant_code': '  P-101 ',
          'age_years': 9,
          'gender': 'Female',
          'grade': 'Grade 4',
        },
        headers: headers);
    expect(created.statusCode, 201);
    final child = await readJsonBody(created);
    expect((child['participant_code'], child['gender'], child['grade']),
        ('P-101', 'Female', 'Grade 4'));
    expect(
        (await app.send('POST', '$apiPrefix/children/',
                jsonBody: {'participant_code': '  '}, headers: headers))
            .statusCode,
        422);
  });
}
