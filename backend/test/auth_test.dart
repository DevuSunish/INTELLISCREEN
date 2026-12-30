import 'package:test/test.dart';

import 'test_helpers.dart';

void main() {
  late TestApp app;

  tearDown(() => app.dispose());

  setUp(() async {
    app = TestApp();
    await app.init();
  });

  test('register, login, and current user', () async {
    final reg = await app.send(
      'POST',
      '$apiPrefix/auth/register',
      jsonBody: {
        'full_name': '  Asha   Menon ',
        'email': 'teacher1@example.com',
        'password': 'safePassword123',
        'role': 'parent',
        'phone': '+91 98765 43210',
      },
    );
    expect(reg.statusCode, 201);
    final body = await readJsonBody(reg);
    expect(body['user']['role'], 'parent');
    expect(body['token_type'], 'bearer');
    expect(body['expires_in'], greaterThan(0));
    expect(body.toString().toLowerCase().contains('password'), isFalse);

    final login = await app.send(
      'POST',
      '$apiPrefix/auth/login',
      jsonBody: {
        'email': 'teacher1@example.com',
        'password': 'safePassword123',
      },
    );
    expect(login.statusCode, 200);
    final loginBody = await readJsonBody(login);
    expect(loginBody['user']['email'], 'teacher1@example.com');

    final me = await app.send(
      'GET',
      '$apiPrefix/auth/me',
      headers: {'authorization': 'Bearer ${loginBody['access_token']}'},
    );
    expect(me.statusCode, 200);
    expect(await readJsonBody(me), {
      'id': body['user']['id'],
      'email': 'teacher1@example.com',
      'role': 'parent',
      'full_name': 'Asha Menon',
      'phone': '+91 98765 43210',
      'uses_google': false,
    });
  });

  test('email is normalized on register and login', () async {
    await registerUser(app, email: '  Mixed.Case@Example.COM ');
    final login = await app.send(
      'POST',
      '$apiPrefix/auth/login',
      jsonBody: {
        'email': 'mixed.case@example.com',
        'password': 'safePassword123',
      },
    );
    expect(login.statusCode, 200);
    final body = await readJsonBody(login);
    expect(body['user']['email'], 'mixed.case@example.com');
  });

  test('register rejects duplicate email regardless of case', () async {
    await registerUser(app, email: 'dup@example.com');
    final duplicate = await app.send(
      'POST',
      '$apiPrefix/auth/register',
      jsonBody: {
        'full_name': 'Dup User',
        'email': 'DUP@EXAMPLE.COM',
        'password': 'safePassword123',
      },
    );
    expect(duplicate.statusCode, 409);
  });

  test('register rejects invalid input', () async {
    const valid = {
      'full_name': 'Asha Menon',
      'email': 'a@example.com',
      'password': 'safePassword123',
    };
    final cases = [
      {...valid, 'email': 'not-an-email'},
      {...valid, 'password': 'short'},
      {...valid, 'role': 'admin'},
      {...valid, 'full_name': ' '},
      {...valid, 'phone': 'abc'},
      {...valid, 'phone': '12'},
      {
        for (final e in valid.entries)
          if (e.key != 'email') e.key: e.value
      },
      {
        for (final e in valid.entries)
          if (e.key != 'full_name') e.key: e.value
      },
    ];
    for (final payload in cases) {
      final res = await app.send(
        'POST',
        '$apiPrefix/auth/register',
        jsonBody: payload,
      );
      expect(res.statusCode, 422);
    }
  });

  test('assessor role and optional phone', () async {
    final response = await app.send(
      'POST',
      '$apiPrefix/auth/register',
      jsonBody: {
        'full_name': 'Ravi K',
        'email': 'ravi@example.com',
        'password': 'safePassword123',
        'role': 'assessor',
        'phone': '  ',
      },
    );
    expect(response.statusCode, 201);
    final user = (await readJsonBody(response))['user'] as Map;
    expect(user['role'], 'assessor');
    expect(user['phone'], isNull);
  });

  test('password is stored hashed with PBKDF2-SHA256', () async {
    await registerUser(
      app,
      email: 'hashed@example.com',
      password: 'safePassword123',
    );
    final user = await app.db.findUserByEmail('hashed@example.com');
    expect(user, isNotNull);
    expect(user!.passwordHash, isNot('safePassword123'));
    expect(user.passwordHash.contains('safePassword123'), isFalse);
    expect(user.passwordHash, startsWith('pbkdf2_sha256\$'));
  });

  test('login rejects invalid credentials uniformly', () async {
    await registerUser(app, email: 'valid@example.com');
    final wrongPassword = await app.send(
      'POST',
      '$apiPrefix/auth/login',
      jsonBody: {'email': 'valid@example.com', 'password': 'incorrect'},
    );
    final unknownUser = await app.send(
      'POST',
      '$apiPrefix/auth/login',
      jsonBody: {'email': 'nobody@example.com', 'password': 'safePassword123'},
    );
    expect(wrongPassword.statusCode, 401);
    expect(unknownUser.statusCode, 401);
    expect(
      await readJsonBody(wrongPassword),
      await readJsonBody(unknownUser),
    );
  });

  test('missing, malformed, tampered, and expired tokens are rejected',
      () async {
    final auth = await registerUser(app);
    final token = auth['access_token'] as String;
    final parts = token.split('.');
    final badHeaders = <Map<String, String>>[
      {},
      {'authorization': token},
      {'authorization': 'Bearer not-a-token'},
      {
        'authorization':
            'Bearer ${parts[0]}.${parts[1]}.${parts[2].substring(0, parts[2].length - 2)}xx',
      },
      {'authorization': 'Basic $token'},
    ];
    for (final headers in badHeaders) {
      final res = await app.send('GET', '$apiPrefix/auth/me', headers: headers);
      expect(res.statusCode, 401);
    }

    final expired = app.security.createAccessToken(
      auth['user']['id'] as int,
      expiresInSeconds: -1,
    );
    final expiredRes = await app.send(
      'GET',
      '$apiPrefix/auth/me',
      headers: {'authorization': 'Bearer $expired'},
    );
    expect(expiredRes.statusCode, 401);

    final deletedToken = app.security.createAccessToken(999999);
    final deletedRes = await app.send(
      'GET',
      '$apiPrefix/auth/me',
      headers: {'authorization': 'Bearer $deletedToken'},
    );
    expect(deletedRes.statusCode, 401);
  });

  test('protected endpoints require authentication', () async {
    final endpoints = <({String method, String path, Object? body})>[
      (method: 'GET', path: '$apiPrefix/children/', body: null),
      (
        method: 'POST',
        path: '$apiPrefix/children/',
        body: {'participant_code': 'x', 'age_years': 7},
      ),
      (method: 'GET', path: '$apiPrefix/children/1', body: null),
      (method: 'POST', path: '$apiPrefix/assessments/', body: {'child_id': 1}),
      (method: 'GET', path: '$apiPrefix/assessments/', body: null),
      (method: 'GET', path: '$apiPrefix/assessments/1', body: null),
      (
        method: 'PATCH',
        path: '$apiPrefix/assessments/1/status',
        body: {'status': 'completed'},
      ),
      (method: 'GET', path: '$apiPrefix/assessments/1/activities', body: null),
      (
        method: 'PUT',
        path: '$apiPrefix/assessments/1/activities/reading',
        body: {'status': 'completed'},
      ),
      (
        method: 'POST',
        path: '$apiPrefix/results/',
        body: {
          'assessment_id': 1,
          'model_version': 'v',
          'result_category': 'c'
        },
      ),
      (method: 'GET', path: '$apiPrefix/results/', body: null),
      (method: 'GET', path: '$apiPrefix/results/1', body: null),
      (method: 'GET', path: '$apiPrefix/progress/1', body: null),
    ];

    for (final ep in endpoints) {
      for (final headers in <Map<String, String>>[
        {},
        {'authorization': 'Bearer invalid'},
      ]) {
        final res = await app.send(
          ep.method,
          ep.path,
          jsonBody: ep.body,
          headers: headers,
        );
        expect(res.statusCode, 401);
      }
    }
  });

  test('public health and root endpoints succeed', () async {
    expect((await app.send('GET', '$apiPrefix/health')).statusCode, 200);
    expect((await app.send('GET', '/')).statusCode, 200);
  });
}
