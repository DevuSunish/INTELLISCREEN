import 'package:test/test.dart';

import 'test_helpers.dart';

void main() {
  late TestApp app;
  late Map<String, String> me;

  setUp(() async {
    app = TestApp();
    await app.init();
    me = await authHeadersFor(app, email: 'me@example.com');
  });
  tearDown(() => app.dispose());

  Future<(int, Map)> put(String path, Object body,
          [Map<String, String>? who]) =>
      app
          .send('PUT', '$apiPrefix$path', jsonBody: body, headers: who ?? me)
          .then((r) async => (r.statusCode, await readJsonBody(r)));

  Future<int> login(String password) async => (await app.send(
        'POST',
        '$apiPrefix/auth/login',
        jsonBody: {'email': 'me@example.com', 'password': password},
      ))
          .statusCode;

  test('the name and phone number can be changed', () async {
    var (status, user) = await put('/auth/me', {
      'full_name': '  Anu   Mathew ',
      'phone': '+91 98765 43210',
      'role': 'assessor',
      'email': 'other@example.com',
    });
    expect(status, 200);
    expect(user['full_name'], 'Anu Mathew');
    expect(user['phone'], '+91 98765 43210');
    // Nothing else can be changed this way.
    expect((user['role'], user['email']), ('parent', 'me@example.com'));
    expect(user['uses_google'], isFalse);

    (status, user) = await put('/auth/me', {'full_name': 'Anu', 'phone': ''});
    expect((status, user['phone']), (200, null));
    expect((await put('/auth/me', {'full_name': 'A'})).$1, 422);
    expect((await put('/auth/me', {'full_name': 'Anu', 'phone': 'x'})).$1, 422);
    expect((await put('/auth/me', {'full_name': 'Anu'}, {})).$1, 401);
  });

  test('the password needs the current one', () async {
    Future<int> change(String current, String next) async => (await put(
          '/auth/password',
          {'current_password': current, 'new_password': next},
        ))
            .$1;
    expect(await change('wrongPassword1', 'newPassword456'), 403);
    expect(await change('safePassword123', 'short'), 422);
    expect(await login('safePassword123'), 200);
    expect(await change('safePassword123', 'newPassword456'), 200);
    expect(await login('safePassword123'), 401);
    expect(await login('newPassword456'), 200);
  });

  test('a Google account has no password to change', () async {
    final id = (await app.db.findUserByEmail('me@example.com'))!.id;
    await app.db.linkGoogle(id);
    final (status, _) = await put('/auth/password', {
      'current_password': 'safePassword123',
      'new_password': 'newPassword456',
    });
    expect(status, 409);
  });
}
