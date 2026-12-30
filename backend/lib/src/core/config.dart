import 'dart:io';

import 'package:dotenv/dotenv.dart';

import '../storage/recording_storage.dart';

/// Application and runtime settings loaded from environment variables and `.env`.
class BackendConfig {
  static const String appName = 'INTELLISCREEN';
  static const String appVersion = '1.0.0';
  static const String apiV1Prefix = '/api/v1';

  /// Largest accepted WAV upload.
  static const int maxRecordingBytes = 200 * 1024 * 1024;
  static const int maxPhotoBytes = 15 * 1024 * 1024;

  /// Local origins allowed to call the API from a browser (Flutter web debug runs).
  static final RegExp corsOriginRegex = RegExp(
    r'^https?://(localhost|127\.0\.0\.1)(:\d+)?$',
  );

  final String databaseUrl;
  final String? configuredTokenSecret;
  final File tokenSecretFile;
  final int accessTokenExpireMinutes;
  final int passwordHashIterations;
  final String host;
  final int port;
  final String screeningAdapter;

  /// Audio recordings (WAV) are stored on this machine's disk; the database
  /// keeps their metadata and path relative to this directory.
  final Directory recordingsDir;

  /// Delete recordings as soon as an assessment's features are extracted.
  /// Off until the model is trusted; until then they are deleted in batches.
  final bool autoDeleteRecordings;

  /// Cloudflare R2 settings. When all four are set, recordings are stored in
  /// R2 instead of [recordingsDir] (needed on hosts without a disk, e.g. Render).
  final String r2AccountId;
  final String r2Bucket;
  final String r2AccessKeyId;
  final String r2SecretAccessKey;

  /// OAuth "Web application" client ID. Google sign-in is off while empty.
  final String googleClientId;

  /// Deepgram key for turning reading recordings into words. Off while empty.
  final String deepgramApiKey;

  /// Sample children for demonstrations (`INTELLISCREEN_DEMO_PROFILES=true`).
  final bool demoProfilesEnabled;

  bool get usesR2 =>
      r2AccountId.isNotEmpty &&
      r2Bucket.isNotEmpty &&
      r2AccessKeyId.isNotEmpty &&
      r2SecretAccessKey.isNotEmpty;

  const BackendConfig({
    required this.databaseUrl,
    required this.configuredTokenSecret,
    required this.tokenSecretFile,
    required this.accessTokenExpireMinutes,
    required this.passwordHashIterations,
    required this.host,
    required this.port,
    required this.screeningAdapter,
    required this.recordingsDir,
    this.autoDeleteRecordings = false,
    this.r2AccountId = '',
    this.r2Bucket = '',
    this.r2AccessKeyId = '',
    this.r2SecretAccessKey = '',
    this.googleClientId = '',
    this.deepgramApiKey = '',
    this.demoProfilesEnabled = false,
  });

  factory BackendConfig.fromEnvironment({
    String? envFilePath,
    Map<String, String>? overrides,
  }) {
    final env = DotEnv(includePlatformEnvironment: true);
    final resolvedEnvFile = envFilePath ?? '${Directory.current.path}/.env';
    if (File(resolvedEnvFile).existsSync()) {
      env.load([resolvedEnvFile]);
    }

    String readEnv(String key, [String fallback = '']) {
      if (overrides != null && overrides.containsKey(key)) {
        return overrides[key]!;
      }
      return (env[key] ?? Platform.environment[key] ?? fallback).trim();
    }

    int readIntEnv(String key, int fallback) {
      final raw = readEnv(key);
      if (raw.isEmpty) return fallback;
      final parsed = int.tryParse(raw);
      if (parsed == null) {
        throw FormatException('Invalid integer value for $key: "$raw"');
      }
      return parsed;
    }

    final dbUrl = readEnv('INTELLISCREEN_DATABASE_URL').isNotEmpty
        ? readEnv('INTELLISCREEN_DATABASE_URL')
        : readEnv('DATABASE_URL');

    final configuredSecret = readEnv('INTELLISCREEN_TOKEN_SECRET');
    final secretFilePath = readEnv(
      'INTELLISCREEN_TOKEN_SECRET_FILE',
      '${Directory.current.path}/.intelliscreen_secret',
    );

    final portValue = readEnv('INTELLISCREEN_PORT').isNotEmpty
        ? readIntEnv('INTELLISCREEN_PORT', 8000)
        : readIntEnv('PORT', 8000);

    return BackendConfig(
      databaseUrl: dbUrl,
      configuredTokenSecret: configuredSecret.isEmpty ? null : configuredSecret,
      tokenSecretFile: File(secretFilePath),
      accessTokenExpireMinutes: readIntEnv(
        'INTELLISCREEN_ACCESS_TOKEN_EXPIRE_MINUTES',
        60 * 24 * 365, // a year: people stay signed in until they sign out
      ),
      passwordHashIterations: readIntEnv(
        'INTELLISCREEN_PASSWORD_HASH_ITERATIONS',
        600000,
      ),
      host: readEnv('INTELLISCREEN_HOST', '0.0.0.0'),
      port: portValue,
      screeningAdapter: readEnv('INTELLISCREEN_SCREENING_ADAPTER'),
      recordingsDir: Directory(
        readEnv(
          'INTELLISCREEN_RECORDINGS_DIR',
          '${Directory.current.path}/recordings',
        ),
      ),
      autoDeleteRecordings:
          readEnv('INTELLISCREEN_AUTO_DELETE_RECORDINGS').toLowerCase() ==
              'true',
      r2AccountId: readEnv('R2_ACCOUNT_ID'),
      r2Bucket: readEnv('R2_BUCKET'),
      r2AccessKeyId: readEnv('R2_ACCESS_KEY_ID'),
      r2SecretAccessKey: readEnv('R2_SECRET_ACCESS_KEY'),
      googleClientId: readEnv('GOOGLE_CLIENT_ID'),
      deepgramApiKey: readEnv('DEEPGRAM_API_KEY'),
      demoProfilesEnabled:
          readEnv('INTELLISCREEN_DEMO_PROFILES').toLowerCase() == 'true',
    );
  }

  /// R2 when configured, otherwise the local recordings folder.
  RecordingStorage recordingStorage() => usesR2
      ? R2RecordingStorage(
          accountId: r2AccountId,
          bucket: r2Bucket,
          accessKeyId: r2AccessKeyId,
          secretAccessKey: r2SecretAccessKey,
        )
      : DiskRecordingStorage(recordingsDir);
}
