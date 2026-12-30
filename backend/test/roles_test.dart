import 'package:test/test.dart';

import 'test_helpers.dart';

void main() {
  late TestApp app;
  late Map<String, String> parent;
  late int childId;

  setUp(() async {
    app = TestApp();
    await app.init();
    parent = await authHeadersFor(app, email: 'parent@example.com');
    final child = await readJsonBody(await app.send(
      'POST',
      '$apiPrefix/children/',
      jsonBody: {'participant_code': 'kid-1', 'age_years': 6},
      headers: parent,
    ));
    expect(child['is_owner'], isTrue);
    childId = child['id'] as int;
  });

  tearDown(() => app.dispose());

  Future<int> status(
    String method,
    String path,
    Map<String, String> headers, [
    Object? body,
  ]) async =>
      (await app.send(method, '$apiPrefix$path',
              headers: headers, jsonBody: body))
          .statusCode;

  test('a child added without a code gets a random one', () async {
    final codes = <String>{};
    for (var i = 0; i < 2; i++) {
      final child = await readJsonBody(await app.send(
          'POST', '$apiPrefix/children/',
          jsonBody: {'age_years': 6}, headers: parent));
      expect(child['participant_code'], matches(r'^IS-[A-Z2-9]{6}$'));
      codes.add(child['participant_code'] as String);
    }
    expect(codes, hasLength(2));
  });

  test('only parents and assessors can register', () async {
    final response =
        await app.send('POST', '$apiPrefix/auth/register', jsonBody: {
      'full_name': 'T',
      'email': 't@example.com',
      'password': 'safePassword123',
      'role': 'teacher',
    });
    expect(response.statusCode, 422);
  });

  test('an invitation gives one assessor access, once', () async {
    final invite = await readJsonBody(await app
        .send('POST', '$apiPrefix/children/$childId/invites', headers: parent));
    expect(invite['link'], 'intelliscreen://invite/${invite['code']}');

    final first =
        await registerUser(app, email: 'a1@example.com', role: 'assessor');
    final second =
        await registerUser(app, email: 'a2@example.com', role: 'assessor');
    final a1 = {'authorization': 'Bearer ${first['access_token']}'};
    final a2 = {'authorization': 'Bearer ${second['access_token']}'};

    // Without an invitation the child is invisible, and it cannot be created.
    expect(await status('GET', '/children/$childId', a1), 404);
    expect(
      await status('POST', '/children/', a1,
          {'participant_code': 'mine', 'age_years': 6}),
      403,
    );

    final body = {'code': invite['code']};
    expect(await status('POST', '/invites/accept', parent, body), 403);
    expect(await status('POST', '/invites/accept', a1, body), 200);
    expect(await status('POST', '/invites/accept', a2, body), 404);

    // The assessor screens but has none of the parent's powers.
    expect(await status('GET', '/children/$childId', a1), 200);
    expect(await status('DELETE', '/children/$childId', a1), 403);
    expect(
      await status('PUT', '/children/$childId/consent', a1, {'consent': true}),
      403,
    );
    expect(await status('POST', '/children/$childId/invites', a1), 403);
  });

  test('a parent can screen their own child', () async {
    final id = (await startAssessment(app, parent, childId))['id'];
    expect(
      await status(
          'PATCH', '/assessments/$id/status', parent, {'status': 'cancelled'}),
      200,
    );
  });

  test('each account resumes only its own open screening', () async {
    final assessor = await inviteAssessor(app, parent, childId);
    await startAssessment(app, assessor, childId);
    final open = await readJsonList(await app.send(
      'GET',
      '$apiPrefix/assessments/',
      headers: parent,
      query: {'child_id': '$childId', 'status': 'in_progress'},
    ));
    expect(open, isEmpty);
  });

  test('an assessor can take a child off their own list only', () async {
    final assessor = await inviteAssessor(app, parent, childId);
    final id = (await startAssessment(app, assessor, childId))['id'];
    const me = 'assessors/me';
    expect(await status('DELETE', '/children/$childId/$me', parent), 409);
    expect(await status('DELETE', '/children/$childId/$me', assessor), 204);
    expect(await status('GET', '/children/$childId', assessor), 404);
    expect(await status('DELETE', '/children/$childId/$me', assessor), 404);
    // The parent still has the child and the screening.
    expect(await status('GET', '/children/$childId', parent), 200);
    expect(await status('GET', '/assessments/$id', parent), 200);
  });

  test('the parent reads the screening and can remove the assessor', () async {
    final assessor = await inviteAssessor(app, parent, childId);
    final id = (await startAssessment(app, assessor, childId))['id'];

    // The parent sees it but cannot change it.
    expect(await status('GET', '/assessments/$id', parent), 200);
    expect(await status('GET', '/assessments/$id/responses', parent), 200);
    expect(
      await status(
          'PATCH', '/assessments/$id/status', parent, {'status': 'cancelled'}),
      404,
    );
    final progress = await readJsonBody(
        await app.send('GET', '$apiPrefix/progress/$childId', headers: parent));
    expect(progress['total_assessments'], 1);

    final assessors = await readJsonList(await app.send(
        'GET', '$apiPrefix/children/$childId/assessors',
        headers: parent));
    final assessorId = (assessors.single as Map)['id'];
    expect(
      await status(
          'DELETE', '/children/$childId/assessors/$assessorId', parent),
      204,
    );
    expect(await status('GET', '/children/$childId', assessor), 404);
    expect(await status('GET', '/assessments/$id', assessor), 404);
    expect(
      await status('PATCH', '/assessments/$id/status', assessor,
          {'status': 'cancelled'}),
      404,
    );
    expect(await status('GET', '/assessments/$id', parent), 200);
  });
}
