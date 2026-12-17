import 'dart:io';

import 'package:test/test.dart';

import 'test_helpers.dart';

const Map<String, dynamic> resultPayload = {
  'model_version': 'test-v1',
  'result_category': 'test_result',
  'confidence_score': 0.75,
  'modality_scores': {'reading': 0.70, 'writing': 0.80, 'audio': 0.65},
};

void main() {
  late TestApp app;
  late Map<String, String> headers;
  late Map<String, String> otherHeaders;

  tearDown(() => app.dispose());

  setUp(() async {
    app = TestApp();
    await app.init();
    headers = await authHeadersFor(app, email: 'primary@example.com');
    otherHeaders = await authHeadersFor(app, email: 'other@example.com');
  });

  group('Children', () {
    test('lists four demo profiles', () async {
      final res =
          await app.send('GET', '$apiPrefix/children/', headers: headers);
      expect(res.statusCode, 200);
      final list = await readJsonList(res);
      expect(
        [
          for (final c in list)
            (c['participant_code'], c['age_years'], c['is_demo']),
        ],
        [
          ('demo-1', 7, true),
          ('demo-2', 6, true),
          ('demo-3', 5, true),
          ('demo-4', 8, true),
        ],
      );
      expect(list.every((c) => c['id'] is int), isTrue);
    });

    test('private child is visible only to owner', () async {
      final created = await app.send(
        'POST',
        '$apiPrefix/children/',
        jsonBody: {'participant_code': 'private-1', 'age_years': 9},
        headers: headers,
      );
      expect(created.statusCode, 201);
      final child = await readJsonBody(created);
      expect(child['is_demo'], isFalse);

      final own = await readJsonList(
        await app.send('GET', '$apiPrefix/children/', headers: headers),
      );
      final other = await readJsonList(
        await app.send('GET', '$apiPrefix/children/', headers: otherHeaders),
      );
      expect(own.map((c) => c['participant_code']), contains('private-1'));
      expect(
        other.map((c) => c['participant_code']),
        isNot(contains('private-1')),
      );

      expect(
        (await app.send(
          'GET',
          '$apiPrefix/children/${child['id']}',
          headers: otherHeaders,
        ))
            .statusCode,
        404,
      );
      expect(
        (await app.send(
          'GET',
          '$apiPrefix/progress/${child['id']}',
          headers: otherHeaders,
        ))
            .statusCode,
        404,
      );
      expect(
        (await app.send(
          'POST',
          '$apiPrefix/assessments/',
          jsonBody: {'child_id': child['id'], 'age_group': '5-7'},
          headers: otherHeaders,
        ))
            .statusCode,
        404,
      );
    });

    test('duplicate participant code is rejected', () async {
      final res = await app.send(
        'POST',
        '$apiPrefix/children/',
        jsonBody: {'participant_code': 'demo-1'},
        headers: headers,
      );
      expect(res.statusCode, 409);
    });
  });

  group('Consent and withdrawal', () {
    Future<Map<String, dynamic>> addChild(String code, {bool? consent}) async =>
        readJsonBody(await app.send(
          'POST',
          '$apiPrefix/children/',
          jsonBody: {
            'participant_code': code,
            if (consent != null) 'audio_consent': consent,
          },
          headers: headers,
        ));

    test('recordings need consent, except for demo profiles', () async {
      final child = await addChild('consent-1');
      expect(child['audio_consent_at'], isNull);
      final assessor = await inviteAssessor(app, headers, child['id'] as int);
      final assessment =
          await startAssessment(app, assessor, child['id'] as int);
      final id = assessment['id'] as int;

      expect((await uploadRecording(app, assessor, id, 'reading')).statusCode,
          403);

      final consented = await readJsonBody(await app.send(
        'PUT',
        '$apiPrefix/children/${child['id']}/consent',
        jsonBody: {'consent': true},
        headers: headers,
      ));
      expect(consented['audio_consent_at'], isNotNull);
      expect((await uploadRecording(app, assessor, id, 'reading')).statusCode,
          200);

      final withdrawn = await readJsonBody(await app.send(
        'PUT',
        '$apiPrefix/children/${child['id']}/consent',
        jsonBody: {'consent': false},
        headers: headers,
      ));
      expect(withdrawn['audio_consent_at'], isNull);
      expect((await uploadRecording(app, assessor, id, 'reading')).statusCode,
          403);

      final demo = await demoChildId(app, headers);
      final demoId = (await startAssessment(app, headers, demo))['id'] as int;
      expect(
          (await uploadRecording(app, headers, demoId, 'reading')).statusCode,
          200);
      expect(
        (await app.send('PUT', '$apiPrefix/children/$demo/consent',
                jsonBody: {'consent': true}, headers: headers))
            .statusCode,
        409,
      );
    });

    test('consent can be given when the child is added', () async {
      final child = await addChild('consent-2', consent: true);
      expect(child['audio_consent_at'], isNotNull);
    });

    test('deleting a child removes their data and recordings', () async {
      final child = await addChild('gone-1', consent: true);
      final childId = child['id'] as int;
      final assessor = await inviteAssessor(app, headers, childId);
      final id = (await startAssessment(app, assessor, childId))['id'] as int;
      final recording = await readJsonBody(
          await uploadRecording(app, assessor, id, 'reading'));
      final file = File('${app.recordingsDir.path}/${recording['file_path']}');
      expect(file.existsSync(), isTrue);

      expect(
        (await app.send('DELETE', '$apiPrefix/children/$childId',
                headers: otherHeaders))
            .statusCode,
        404,
      );
      expect(
        (await app.send('DELETE', '$apiPrefix/children/$childId',
                headers: headers))
            .statusCode,
        204,
      );
      expect(file.existsSync(), isFalse);
      expect(
        (await app.send('GET', '$apiPrefix/children/$childId',
                headers: headers))
            .statusCode,
        404,
      );
      expect(
        (await app.send('GET', '$apiPrefix/assessments/$id', headers: headers))
            .statusCode,
        404,
      );
      // The code can be used again.
      expect((await addChild('gone-1'))['id'], isNotNull);
    });

    test('demo profiles cannot be deleted', () async {
      final demo = await demoChildId(app, headers);
      expect(
        (await app.send('DELETE', '$apiPrefix/children/$demo',
                headers: headers))
            .statusCode,
        409,
      );
    });
  });

  group('Assessments', () {
    test('start assessment for demo child', () async {
      final childId = await demoChildId(app, headers, 'demo-2');
      final res = await app.send(
        'POST',
        '$apiPrefix/assessments/',
        jsonBody: {'child_id': childId, 'age_group': '5-7'},
        headers: headers,
      );
      expect(res.statusCode, 201);
      final assessment = await readJsonBody(res);
      expect(assessment['child_id'], childId);
      expect(assessment['status'], 'in_progress');
      expect(assessment['assessment_type'], 'screening');
      expect(assessment['activities'], isEmpty);
      expect(assessment['has_result'], isFalse);

      final fetched = await app.send(
        'GET',
        '$apiPrefix/assessments/${assessment['id']}',
        headers: headers,
      );
      expect(fetched.statusCode, 200);
      expect((await readJsonBody(fetched))['id'], assessment['id']);
    });

    test('start assessment is idempotent while in progress', () async {
      final childId = await demoChildId(app, headers);
      final first = await app.send(
        'POST',
        '$apiPrefix/assessments/',
        jsonBody: {'child_id': childId, 'age_group': '5-7'},
        headers: headers,
      );
      final retry = await app.send(
        'POST',
        '$apiPrefix/assessments/',
        jsonBody: {'child_id': childId, 'age_group': '5-7'},
        headers: headers,
      );
      expect(first.statusCode, 201);
      expect(retry.statusCode, 200);
      final firstBody = await readJsonBody(first);
      final retryBody = await readJsonBody(retry);
      expect(retryBody['id'], firstBody['id']);
    });

    test('status transitions enforce completion of all activities', () async {
      final childId = await demoChildId(app, headers);
      final assessmentId =
          (await startAssessment(app, headers, childId))['id'] as int;
      final url = '$apiPrefix/assessments/$assessmentId/status';

      final invalid = await app.send(
        'PATCH',
        url,
        jsonBody: {'status': 'pending'},
        headers: headers,
      );
      expect(invalid.statusCode, 422);

      final early = await app.send(
        'PATCH',
        url,
        jsonBody: {'status': 'completed'},
        headers: headers,
      );
      expect(early.statusCode, 409);
      expect((await readJsonBody(early))['detail'], contains('Remaining'));

      await completeAllActivities(app, headers, assessmentId);
      final completed = await app.send(
        'PATCH',
        url,
        jsonBody: {'status': 'completed'},
        headers: headers,
      );
      expect(completed.statusCode, 200);
      final completedBody = await readJsonBody(completed);
      expect(completedBody['status'], 'completed');
      expect(completedBody['completed_at'], isNotNull);

      expect(
        (await app.send(
          'PATCH',
          url,
          jsonBody: {'status': 'completed'},
          headers: headers,
        ))
            .statusCode,
        200,
      );
      expect(
        (await app.send(
          'PATCH',
          url,
          jsonBody: {'status': 'in_progress'},
          headers: headers,
        ))
            .statusCode,
        409,
      );
      expect(
        (await app.send(
          'PATCH',
          url,
          jsonBody: {'status': 'cancelled'},
          headers: headers,
        ))
            .statusCode,
        409,
      );
    });
  });

  group('Activities', () {
    test('create, update, and list without duplicates', () async {
      final childId = await demoChildId(app, headers);
      final assessmentId =
          (await startAssessment(app, headers, childId))['id'] as int;
      final url = '$apiPrefix/assessments/$assessmentId/activities';

      final created = await app.send(
        'PUT',
        '$url/reading',
        jsonBody: {'status': 'in_progress'},
        headers: headers,
      );
      expect(created.statusCode, 200);
      final createdBody = await readJsonBody(created);

      await recordModuleData(app, headers, assessmentId, 'reading');
      final updated = await app.send(
        'PUT',
        '$url/reading',
        jsonBody: {'status': 'completed'},
        headers: headers,
      );
      expect(updated.statusCode, 200);
      final updatedBody = await readJsonBody(updated);
      expect(updatedBody['id'], createdBody['id']);
      expect(updatedBody['status'], 'completed');

      await app.send(
        'PUT',
        '$url/memory',
        jsonBody: {'status': 'in_progress'},
        headers: headers,
      );

      final listed = await readJsonList(
        await app.send('GET', url, headers: headers),
      );
      expect(
        {for (final a in listed) (a['activity_key'], a['status'])},
        {('reading', 'completed'), ('memory', 'in_progress')},
      );
    });

    test('activities of finished assessment are read-only', () async {
      final childId = await demoChildId(app, headers);
      final assessmentId = await completeAssessment(app, headers, childId);
      final res = await app.send(
        'PUT',
        '$apiPrefix/assessments/$assessmentId/activities/reading',
        jsonBody: {'status': 'in_progress'},
        headers: headers,
      );
      expect(res.statusCode, 409);
    });
  });

  group('Results & Progress', () {
    test('save and get result, reject invalid or duplicate results', () async {
      final childId = await demoChildId(app, headers);
      final assessmentId = await completeAssessment(app, headers, childId);

      final created = await app.send(
        'POST',
        '$apiPrefix/results/',
        jsonBody: {'assessment_id': assessmentId, ...resultPayload},
        headers: headers,
      );
      expect(created.statusCode, 201);
      final resultId = (await readJsonBody(created))['id'] as int;

      final fetched = await app.send(
        'GET',
        '$apiPrefix/results/$resultId',
        headers: headers,
      );
      expect(fetched.statusCode, 200);
      final data = await readJsonBody(fetched);
      expect(data['confidence_score'], 0.75);
      expect(data['modality_scores'], resultPayload['modality_scores']);

      expect(
        (await app.send(
          'POST',
          '$apiPrefix/results/',
          jsonBody: {'assessment_id': assessmentId, ...resultPayload},
          headers: headers,
        ))
            .statusCode,
        409,
      );
    });

    test('progress history returns UTC timestamps and per-account isolation',
        () async {
      final childId = await demoChildId(app, headers, 'demo-4');
      final withResult = await completeAssessment(app, headers, childId);
      await app.send(
        'POST',
        '$apiPrefix/results/',
        jsonBody: {'assessment_id': withResult, ...resultPayload},
        headers: headers,
      );
      final withoutResult = await completeAssessment(app, headers, childId);
      final openId =
          (await startAssessment(app, headers, childId))['id'] as int;
      await app.send(
        'PUT',
        '$apiPrefix/assessments/$openId/activities/ran',
        jsonBody: {'status': 'in_progress'},
        headers: headers,
      );

      final res = await app.send(
        'GET',
        '$apiPrefix/progress/$childId',
        headers: headers,
      );
      expect(res.statusCode, 200);
      final progress = await readJsonBody(res);
      expect(progress['participant_code'], 'demo-4');
      expect(progress['total_assessments'], 3);
      expect(progress['completed_assessments'], 2);
      expect(progress['in_progress_assessments'], 1);
      expect(progress['results_available'], 1);

      final history = progress['assessment_history'] as List;
      expect(history.length, 3);
      expect(
        (history.first['assessment_date'] as String).endsWith('Z'),
        isTrue,
      );
      expect(withResult != withoutResult, isTrue);

      final otherProgress = await readJsonBody(
        await app.send(
          'GET',
          '$apiPrefix/progress/$childId',
          headers: otherHeaders,
        ),
      );
      expect(otherProgress['total_assessments'], 0);
    });
  });
}
