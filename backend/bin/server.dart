import 'dart:io';

import 'package:intelliscreen_backend/intelliscreen_backend.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

Future<void> main(List<String> args) async {
  final config = BackendConfig.fromEnvironment();
  final security = SecurityService.fromConfig(
    configuredSecret: config.configuredTokenSecret,
    secretFile: config.tokenSecretFile,
    accessTokenExpireMinutes: config.accessTokenExpireMinutes,
    passwordHashIterations: config.passwordHashIterations,
  );

  // Fail at startup, not on first use, if the adapter setting is invalid.
  final adapter = loadAdapter(config.screeningAdapter);

  final db = PostgresDatabaseStore.fromUrl(
    config.databaseUrl,
    showDemoProfiles: config.demoProfilesEnabled,
  );
  await db.initDb();

  final storage = config.recordingStorage();
  if (!config.usesR2 && Platform.environment.containsKey('RENDER')) {
    stderr.writeln(
      'WARNING: recordings are saved on Render\'s temporary disk and are LOST '
      'when the server sleeps or restarts. Set R2_ACCOUNT_ID, R2_BUCKET, '
      'R2_ACCESS_KEY_ID and R2_SECRET_ACCESS_KEY before real screenings.',
    );
  }
  final handler = buildApiHandler(
    db: db,
    security: security,
    adapterProvider: () => adapter,
    recordingStorage: storage,
    verifyGoogle: config.googleClientId.isEmpty
        ? null
        : googleTokenVerifier(config.googleClientId),
    transcribe: config.deepgramApiKey.isEmpty
        ? null
        : deepgramTranscriber(config.deepgramApiKey),
  );

  final server = await shelf_io.serve(handler, config.host, config.port);
  stdout.writeln(
    'INTELLISCREEN Dart Shelf API listening on http://${server.address.host}:${server.port} '
    '(Neon PostgreSQL, ${storage.description}, '
    'speech to text ${config.deepgramApiKey.isEmpty ? 'off' : 'on'})',
  );

  Future<void> shutdown(ProcessSignal _) async {
    stdout.writeln('Shutting down INTELLISCREEN server...');
    await server.close(force: true);
    await db.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
