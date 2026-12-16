import 'dart:async';

import 'package:intelliscreen_backend/intelliscreen_backend.dart';
import 'package:test/test.dart';

import 'test_helpers.dart';

class RecordingAdapter implements ScreeningModelAdapter {
  Object? output;
  Exception? error;
  final List<ScreeningInput> calls = [];

  RecordingAdapter({
    this.output = const ScreeningModelOutput(
      modelVersion: 'test-model-1',
      resultCategory: 'monitor',
      confidenceScore: 0.82,
      modalityScores: {'reading': 0.8},
    ),
    this.error,
  });

  @override
  FutureOr<Object?> predict(ScreeningInput screeningInput) {
    calls.add(screeningInput);
    if (error != null) throw error!;
    return output;
  }
}

void main() {
  late TestApp app;
  late Map<String, String> headers;
  late Map<String, String> otherHeaders;

  tearDown(() => app.dispose());

  setUp(() async {
    app = TestApp();
    await app.init();
    headers = await authHeadersFor(app, email: 'screen@example.com');
    otherHeaders = await authHeadersFor(app, email: 'other@example.com');
  });

  test('app works without a configured screening model', () async {
    final childId = await demoChildId(app, headers);
    final assessmentId = await completeAssessment(app, headers, childId);

    final res = await app.send(
      'POST',
      '$apiPrefix/assessments/$assessmentId/screening',
      headers: headers,
    );
    expect(res.statusCode, 503);
    expect(
      (await readJsonBody(res))['detail'],
      contains('No screening model is configured'),
    );
  });

  test('completing an assessment does not invoke the screening model',
      () async {
    final adapter = RecordingAdapter();
    app.adapter = adapter;
    final childId = await demoChildId(app, headers);
    await completeAssessment(app, headers, childId);
    expect(adapter.calls, isEmpty);
  });

  test('successful inference is saved and not repeated on retry', () async {
    final adapter = RecordingAdapter();
    app.adapter = adapter;
    final childId = await demoChildId(app, headers, 'demo-4');
    final assessmentId = await completeAssessment(app, headers, childId);

    final created = await app.send(
      'POST',
      '$apiPrefix/assessments/$assessmentId/screening',
      headers: headers,
    );
    expect(created.statusCode, 201);
    final result = await readJsonBody(created);
    expect(result['assessment_id'], assessmentId);
    expect(result['model_version'], 'test-model-1');

    expect(adapter.calls.length, 1);
    final input = adapter.calls.single;
    expect(input.participantCode, 'demo-4');
    expect(input.childAgeYears, 8);
    expect(input.inputs, isEmpty);

    final again = await app.send(
      'POST',
      '$apiPrefix/assessments/$assessmentId/screening',
      headers: headers,
    );
    expect(again.statusCode, 200);
    expect((await readJsonBody(again))['id'], result['id']);
    expect(adapter.calls.length, 1);
  });

  test('invalid model output is rejected with 502 and recorded as failed',
      () async {
    final badOutputs = <Object?>[
      {'model_version': 'm', 'result_category': 'c', 'confidence_score': 1.2},
      {
        'model_version': 'm',
        'result_category': 'c',
        'modality_scores': {'audio': -0.1},
      },
      {'model_version': 'm'},
      {'model_version': '', 'result_category': 'c'},
      {'model_version': 'm', 'result_category': 'c', 'diagnosis': 'x'},
      const ScreeningModelOutput.unvalidated(
        modelVersion: 'm',
        resultCategory: 'c',
        confidenceScore: 7.0,
      ),
      'not a result',
      null,
    ];

    final adapter = RecordingAdapter();
    app.adapter = adapter;

    for (final bad in badOutputs) {
      adapter.output = bad;
      final childId = await demoChildId(app, headers);
      final assessmentId = await completeAssessment(app, headers, childId);
      final res = await app.send(
        'POST',
        '$apiPrefix/assessments/$assessmentId/screening',
        headers: headers,
      );
      expect(res.statusCode, 502);
      final saved = await app.send(
        'GET',
        '$apiPrefix/assessments/$assessmentId',
        headers: headers,
      );
      final body = await readJsonBody(saved);
      expect(body['inference_status'], 'failed');
      expect(body['inference_error'], startsWith('Invalid model output'));
      expect(body['has_result'], isFalse);
    }
  });

  test('failed inference is recorded and can be retried', () async {
    final adapter = RecordingAdapter(
      error: const ModelUnavailableError('weights not found'),
    );
    app.adapter = adapter;
    final childId = await demoChildId(app, headers);
    final assessmentId = await completeAssessment(app, headers, childId);

    final unavailable = await app.send(
      'POST',
      '$apiPrefix/assessments/$assessmentId/screening',
      headers: headers,
    );
    expect(unavailable.statusCode, 503);

    adapter.error = null;
    final retried = await app.send(
      'POST',
      '$apiPrefix/assessments/$assessmentId/screening',
      headers: headers,
    );
    expect(retried.statusCode, 201);
  });

  test('screening enforces authentication and ownership', () async {
    app.adapter = RecordingAdapter();
    final childId = await demoChildId(app, headers);
    final assessmentId = await completeAssessment(app, headers, childId);

    expect(
      (await app.send(
        'POST',
        '$apiPrefix/assessments/$assessmentId/screening',
      ))
          .statusCode,
      401,
    );
    expect(
      (await app.send(
        'POST',
        '$apiPrefix/assessments/$assessmentId/screening',
        headers: otherHeaders,
      ))
          .statusCode,
      404,
    );
  });

  test('loadAdapter validates adapter registry specs', () {
    expect(loadAdapter(''), isNull);
    expect(
      () => loadAdapter('unknown_adapter'),
      throwsA(isA<ScreeningAdapterConfigError>()),
    );
  });
}
