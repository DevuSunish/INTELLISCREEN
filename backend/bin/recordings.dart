import 'dart:io';

import 'package:intelliscreen_backend/intelliscreen_backend.dart';

const _usage = '''
Delete WAV recordings once their audio features have been extracted.

  dart run bin/recordings.dart mark-extracted <assessment id> [...]
      Record that the features of these completed assessments were extracted.
      With INTELLISCREEN_AUTO_DELETE_RECORDINGS=true their recordings are
      deleted at once; otherwise they wait for "purge --yes".

  dart run bin/recordings.dart purge
      List the recordings that would be deleted. Nothing is deleted.

  dart run bin/recordings.dart purge --yes
      Delete those recordings. The extracted features and the database record
      that each recording existed are kept.
''';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.first == '--help' || args.first == '-h') {
    stdout.write(_usage);
    return;
  }
  final config = BackendConfig.fromEnvironment();
  final db = PostgresDatabaseStore.fromUrl(config.databaseUrl);
  final admin = RecordingsAdmin(
    db,
    config.recordingStorage(),
    autoDelete: config.autoDeleteRecordings,
  );
  try {
    await db.initDb();
    switch (args.first) {
      case 'mark-extracted':
        final ids = args.skip(1).map(int.tryParse).toList();
        if (ids.isEmpty || ids.contains(null)) {
          stderr.writeln('Give one or more assessment ids (numbers).');
          exitCode = 64;
          return;
        }
        final result = await admin.markExtracted(ids.cast<int>());
        stdout.writeln(
            'Marked as extracted: ${result.marked.isEmpty ? 'none' : result.marked.join(', ')}');
        final skipped = ids.where((id) => !result.marked.contains(id)).toList();
        if (skipped.isNotEmpty) {
          stdout.writeln(
              'Not marked (unknown, not completed, or already marked): ${skipped.join(', ')}');
        }
        if (config.autoDeleteRecordings) {
          stdout.writeln(
              'Automatic deletion is on: deleted ${result.deleted.length} recording(s).');
        } else {
          stdout.writeln('Recordings are kept until "purge --yes".');
        }
      case 'purge':
        final confirm = args.contains('--yes');
        final recordings = await admin.purge(confirm: confirm);
        for (final r in recordings) {
          stdout.writeln('  assessment ${r.assessmentId}  ${r.filePath}');
        }
        if (recordings.isEmpty) {
          stdout.writeln('No recordings waiting to be deleted.');
        } else if (confirm) {
          stdout.writeln('Deleted ${recordings.length} recording(s).');
        } else {
          stdout.writeln('${recordings.length} recording(s) would be deleted. '
              'Run "purge --yes" to delete them.');
        }
      default:
        stderr.write(_usage);
        exitCode = 64;
    }
  } finally {
    await db.close();
  }
}
