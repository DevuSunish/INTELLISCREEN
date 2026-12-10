import 'dart:io';

import 'package:intelliscreen_backend/intelliscreen_backend.dart';
import 'package:test/test.dart';

import 'test_helpers.dart';

void main() {
  late TestApp app;
  late Map<String, String> headers;

  setUp(() async {
    app = TestApp();
    await app.init();
    headers = await authHeadersFor(app);
  });
  tearDown(() => app.dispose());

  Future<List<File>> files(int assessmentId) async {
    final listed = await app.db.listRecordings(assessmentId);
    return [
      for (final r in listed) File('${app.recordingsDir.path}/${r.filePath}')
    ];
  }

  test('only completed assessments can be marked, once', () async {
    final child = await demoChildId(app, headers);
    final done = await completeAssessment(app, headers, child);
    final open = (await startAssessment(
        app, headers, await demoChildId(app, headers, 'demo-2')))['id'] as int;
    final admin =
        RecordingsAdmin(app.db, DiskRecordingStorage(app.recordingsDir));

    expect((await admin.markExtracted([done, open, 9999])).marked, [done]);
    expect((await admin.markExtracted([done])).marked, isEmpty);
    final assessment = await app.db.findOwnedAssessment(1, done);
    expect(assessment!.featuresExtractedAt, isNotNull);
  });

  test('batch mode: recordings stay until purge is confirmed', () async {
    final id =
        await completeAssessment(app, headers, await demoChildId(app, headers));
    final wavs = await files(id);
    expect(wavs, hasLength(3));
    final admin =
        RecordingsAdmin(app.db, DiskRecordingStorage(app.recordingsDir));

    expect(await admin.purge(confirm: false), isEmpty); // not extracted yet
    final marked = await admin.markExtracted([id]);
    expect(marked.deleted, isEmpty);
    expect(wavs.every((f) => f.existsSync()), isTrue);

    final listed = await admin.purge(confirm: false);
    expect(listed, hasLength(3));
    expect(wavs.every((f) => f.existsSync()), isTrue,
        reason: 'listing deletes nothing');

    expect(await admin.purge(confirm: true), hasLength(3));
    expect(wavs.any((f) => f.existsSync()), isFalse);
    final rows = await app.db.listRecordings(id);
    expect(rows.every((r) => r.deletedAt != null), isTrue,
        reason: 'rows are kept');
    expect(await admin.purge(confirm: false), isEmpty);
  });

  test('automatic mode deletes as soon as features are extracted', () async {
    final id =
        await completeAssessment(app, headers, await demoChildId(app, headers));
    final other = await completeAssessment(
        app, headers, await demoChildId(app, headers, 'demo-2'));
    final admin = RecordingsAdmin(
        app.db, DiskRecordingStorage(app.recordingsDir),
        autoDelete: true);

    final result = await admin.markExtracted([id]);
    expect(result.deleted.map((r) => r.assessmentId).toSet(), {id});
    expect((await files(id)).any((f) => f.existsSync()), isFalse);
    expect((await files(other)).every((f) => f.existsSync()), isTrue,
        reason: 'other assessments keep their recordings');
  });
}
