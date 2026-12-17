import 'package:intelliscreen_backend/intelliscreen_backend.dart';
import 'package:test/test.dart';

import 'test_helpers.dart';

void main() {
  const path = '$apiPrefix/auth/google';
  late TestApp app;

  setUp(() async {
    app = TestApp(
      verifyGoogle: (token) async => token == 'good'
          ? (email: 'asha@example.com', name: 'Asha Menon')
          : null,
    );
    await app.init();
  });
  tearDown(() => app.dispose());

  test('a first sign-in asks for the role, then creates the account', () async {
    var response = await app.send('POST', path, jsonBody: {'id_token': 'good'});
    expect(await readJsonBody(response), {
      'needs_profile': true,
      'email': 'asha@example.com',
      'full_name': 'Asha Menon',
    });

    response = await app.send('POST', path, jsonBody: {
      'id_token': 'good',
      'role': 'parent',
      'phone': '+91 98765 43210',
    });
    expect(response.statusCode, 201);
    final created = await readJsonBody(response);
    expect(created['user']['role'], 'parent');
    expect(created['access_token'], isNotEmpty);

    response = await app.send('POST', path, jsonBody: {'id_token': 'good'});
    expect(response.statusCode, 200);
    final again = await readJsonBody(response);
    expect(again['user']['id'], created['user']['id']);

    // No password opens a Google account.
    response = await app.send(
      'POST',
      '$apiPrefix/auth/login',
      jsonBody: {'email': 'asha@example.com', 'password': 'google'},
    );
    expect(response.statusCode, 401);
  });

  test('an untrusted token is rejected', () async {
    final response =
        await app.send('POST', path, jsonBody: {'id_token': 'forged'});
    expect(response.statusCode, 401);
  });

  test('Google opens a password account and retires its password', () async {
    final first = await registerUser(app, email: 'asha@example.com');
    final response =
        await app.send('POST', path, jsonBody: {'id_token': 'good'});
    expect(response.statusCode, 200);
    expect((await readJsonBody(response))['user']['id'], first['user']['id']);

    final login = await app.send('POST', '$apiPrefix/auth/login', jsonBody: {
      'email': 'asha@example.com',
      'password': 'safePassword123',
    });
    expect(login.statusCode, 401);
  });

  test('only current, verified tokens issued to this app pass', () {
    final claims = <String, dynamic>{
      'aud': 'mine',
      'iss': 'https://accounts.google.com',
      'exp': '2000',
      'email_verified': 'true',
      'email': 'A@Example.com',
    };
    final now = DateTime.fromMillisecondsSinceEpoch(1000 * 1000);
    GoogleIdentity? check(Map<String, dynamic> changes) =>
        identityFromClaims({...claims, ...changes}, 'mine', now: now);

    expect(check({})?.email, 'a@example.com');
    expect(check({'aud': 'other'}), isNull);
    expect(check({'iss': 'evil.example'}), isNull);
    expect(check({'exp': '999'}), isNull);
    expect(check({'email_verified': 'false'}), isNull);
  });
}
