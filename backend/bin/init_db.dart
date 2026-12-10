import 'dart:io';

import 'package:intelliscreen_backend/intelliscreen_backend.dart';

Future<void> main() async {
  final config = BackendConfig.fromEnvironment();
  final db = PostgresDatabaseStore.fromUrl(config.databaseUrl);
  try {
    await db.initDb();
    stdout.writeln('INTELLISCREEN Neon PostgreSQL database initialized.');
  } finally {
    await db.close();
  }
}
