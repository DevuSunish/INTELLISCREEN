// Photos of the handwriting sheets, kept in the database.
import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:intelliscreen_backend/src/api/photos.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'test_helpers.dart';

Uint8List photo({int width = 60, int height = 40, bool located = false}) {
  final picture = Image(width: width, height: height);
  fill(picture, color: ColorRgb8(250, 250, 250));
  if (located) {
    picture.exif.imageIfd.orientation = 6; // turned a quarter
    picture.exif.imageIfd['Make'] = 'SECRETPHONE';
    picture.exif.gpsIfd['GPSLatitudeRef'] = 'N';
  }
  return encodeJpg(picture);
}

void main() {
  late TestApp app;
  late Map<String, String> parent;
  late Map<String, String> assessor;
  late int childId;
  late int id;
  late String copyId;

  Future<Response> upload(
    Map<String, String> headers,
    List<int> data, {
    String? itemId,
  }) =>
      app.send(
        'PUT',
        '$apiPrefix/assessments/$id/photos/${itemId ?? copyId}',
        rawBody: [
          ...utf8.encode('--b\r\ncontent-disposition: form-data; name="file"; '
              'filename="p.jpg"\r\ncontent-type: image/jpeg\r\n\r\n'),
          ...data,
          ...utf8.encode('\r\n--b--\r\n'),
        ],
        headers: {
          ...headers,
          'content-type': 'multipart/form-data; boundary=b',
        },
      );

  Future<Response> call(String method, String path, Map<String, String> h) =>
      app.send(method, '$apiPrefix/assessments/$id/photos$path', headers: h);

  setUp(() async {
    app = TestApp();
    await app.init();
    parent = await authHeadersFor(app);
    childId = (await readJsonBody(await app.send(
      'POST',
      '$apiPrefix/children/',
      jsonBody: {
        'participant_code': 'P-1',
        'age_years': 9,
        'photo_consent': true,
      },
      headers: parent,
    )))['id'] as int;
    assessor = await inviteAssessor(app, parent, childId);
    id = (await startAssessment(app, assessor, childId, '8-10'))['id'] as int;
    final content = await readJsonBody(await app.send(
      'GET',
      '$apiPrefix/assessments/$id/content',
      headers: assessor,
    ));
    copyId = ((content['handwriting'] as Map)['copy'] as Map)['id'] as String;
  });
  tearDown(() => app.dispose());

  test('a photo is saved, shown, replaced and deleted', () async {
    expect((await upload(assessor, photo())).statusCode, 200);
    expect((await upload(assessor, photo(width: 90))).statusCode, 200);
    final listed = await readJsonList(await call('GET', '', assessor));
    expect([for (final p in listed) p['item_id']], [copyId]);

    // The parent of the child sees it too.
    final body = await readJsonBody(await call('GET', '/$copyId', parent));
    final shown = decodeJpg(base64Decode(body['jpeg_base64'] as String))!;
    expect(shown.width, 90);

    expect((await call('DELETE', '/$copyId', assessor)).statusCode, 204);
    expect((await call('DELETE', '/$copyId', assessor)).statusCode, 204);
    expect((await call('GET', '/$copyId', assessor)).statusCode, 404);
    expect(await readJsonList(await call('GET', '', assessor)), isEmpty);
  });

  test('place and phone details are removed, and the photo is upright',
      () async {
    final original = photo(located: true);
    expect(latin1.decode(original), contains('SECRETPHONE'));
    final cleaned = await cleanPhoto(original);
    expect(latin1.decode(cleaned), isNot(contains('SECRETPHONE')));
    final picture = decodeJpg(cleaned)!;
    expect(picture.exif.gpsIfd.isEmpty, isTrue);
    expect((picture.width, picture.height), (40, 60));
  });

  test('large photos are made smaller', () async {
    final picture = decodeJpg(await cleanPhoto(photo(width: 2400, height: 30)));
    expect(picture!.width, maxPhotoSide);
  });

  test('other files, tasks and accounts are refused', () async {
    expect((await upload(assessor, utf8.encode('no picture'))).statusCode, 422);
    expect((await upload(assessor, photo(), itemId: 'X')).statusCode, 404);
    await upload(assessor, photo());
    final stranger = await authHeadersFor(app, email: 'other@example.com');
    expect((await upload(stranger, photo())).statusCode, 404);
    for (final method in ['GET', 'DELETE']) {
      expect((await call(method, '/$copyId', stranger)).statusCode, 404);
    }
    expect((await call('GET', '/$copyId', assessor)).statusCode, 200);
  });

  test('a finished assessment takes no photo but one can be deleted', () async {
    await upload(assessor, photo());
    await app.send('PATCH', '$apiPrefix/assessments/$id/status',
        jsonBody: {'status': 'cancelled'}, headers: assessor);
    expect((await upload(assessor, photo())).statusCode, 409);
    expect((await call('DELETE', '/$copyId', parent)).statusCode, 204);
    expect(await app.db.findPhoto(id, copyId), isNull);
  });

  Future<Response> consent(Map<String, Object> body) =>
      app.send('PUT', '$apiPrefix/children/$childId/consent',
          jsonBody: body, headers: parent);

  Future<Response> complete() => app.send(
        'PUT',
        '$apiPrefix/assessments/$id/activities/handwriting',
        jsonBody: {'status': 'completed'},
        headers: assessor,
      );

  test('photos need their own consent, apart from audio', () async {
    final withdrawn = await readJsonBody(await consent({
      'photo_consent': false,
      'consent': true,
    }));
    expect(withdrawn['photo_consent_at'], isNull);
    expect(withdrawn['audio_consent_at'], isNotNull);
    expect((await upload(assessor, photo())).statusCode, 403);

    final given = await readJsonBody(await consent({'photo_consent': true}));
    expect(given['photo_consent_at'], isNotNull);
    expect(given['audio_consent_at'], isNotNull, reason: 'left as it was');
    expect((await upload(assessor, photo())).statusCode, 200);
    expect((await consent({})).statusCode, 422);
  });

  test('handwriting needs both photos, unless consent was not given', () async {
    final dictationId = copyId.replaceFirst('COPY', 'DICT');
    for (final item in [copyId, dictationId]) {
      await app.send('PUT', '$apiPrefix/assessments/$id/responses/$item',
          jsonBody: {'duration_ms': 1000}, headers: assessor);
    }
    await upload(assessor, photo());
    final refused = await complete();
    expect(refused.statusCode, 409);
    expect(await refused.readAsString(), contains('photo for $dictationId'));
    await upload(assessor, photo(), itemId: dictationId);
    expect((await complete()).statusCode, 200);

    await call('DELETE', '/$copyId', assessor);
    expect((await complete()).statusCode, 409);
    await consent({'photo_consent': false});
    expect((await complete()).statusCode, 200);
  });

  test('deleting the child deletes the photos', () async {
    await upload(assessor, photo());
    await app.send('DELETE', '$apiPrefix/children/$childId', headers: parent);
    expect(await app.db.findPhoto(id, copyId), isNull);
  });
}
