import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';

import 'package:postgres/postgres.dart';

import '../core/constants.dart';
import '../core/speech_to_text.dart';
import '../models/models.dart';
import '../screening/adapter.dart';
import 'overview.dart';
import 'store.dart';

/// Parsed Neon / PostgreSQL connection parameters.
class PostgresConnectionConfig {
  final Endpoint endpoint;
  final SslMode sslMode;

  const PostgresConnectionConfig({
    required this.endpoint,
    required this.sslMode,
  });

  factory PostgresConnectionConfig.fromUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      throw const FormatException(
        'INTELLISCREEN_DATABASE_URL is not set. Configure a Neon PostgreSQL connection string.',
      );
    }

    final uri = Uri.parse(trimmed);
    if (uri.scheme != 'postgres' && uri.scheme != 'postgresql') {
      throw FormatException(
        'Unsupported database scheme "${uri.scheme}". Expected postgresql:// or postgres://.',
      );
    }
    if (uri.host.isEmpty) {
      throw const FormatException('PostgreSQL URL is missing a host.');
    }

    final dbName = uri.pathSegments.isNotEmpty
        ? Uri.decodeComponent(uri.pathSegments.first)
        : 'neondb';

    String? username;
    String? password;
    if (uri.userInfo.isNotEmpty) {
      final colonIdx = uri.userInfo.indexOf(':');
      if (colonIdx == -1) {
        username = Uri.decodeComponent(uri.userInfo);
      } else {
        username = Uri.decodeComponent(uri.userInfo.substring(0, colonIdx));
        password = Uri.decodeComponent(uri.userInfo.substring(colonIdx + 1));
      }
    }

    final sslParam = uri.queryParameters['sslmode']?.toLowerCase();
    final SslMode sslMode;
    switch (sslParam) {
      case 'disable':
        sslMode = SslMode.disable;
      case 'verify-full':
      case 'verify_full':
        sslMode = SslMode.verifyFull;
      case 'require':
      case 'verify-ca':
      case 'prefer':
      case 'allow':
      case null:
      default:
        // Neon requires TLS; default to SslMode.require unless explicitly disabled.
        sslMode = SslMode.require;
    }

    return PostgresConnectionConfig(
      endpoint: Endpoint(
        host: uri.host,
        port: uri.hasPort ? uri.port : 5432,
        database: dbName,
        username: username,
        password: password,
      ),
      sslMode: sslMode,
    );
  }
}

/// PostgreSQL persistence store backed by Neon (using `package:postgres` Pool).
class PostgresDatabaseStore implements DatabaseStore {
  final Pool _pool;

  /// Whether the four sample children are created and shown. Turning this off
  /// hides them; nothing already saved is deleted.
  final bool showDemoProfiles;

  List<String> get _demoCodes =>
      showDemoProfiles ? demoParticipantCodes.toList() : const <String>[];

  PostgresDatabaseStore._(this._pool, this.showDemoProfiles);

  factory PostgresDatabaseStore.fromUrl(
    String databaseUrl, {
    int maxConnectionCount = 5,
    bool showDemoProfiles = false,
  }) {
    final parsed = PostgresConnectionConfig.fromUrl(databaseUrl);
    final pool = Pool.withEndpoints(
      [parsed.endpoint],
      settings: PoolSettings(
        maxConnectionCount: maxConnectionCount,
        sslMode: parsed.sslMode,
        // Neon's free plan closes connections after 5 idle minutes. Replace
        // them earlier, so a request never meets a dead one.
        maxConnectionAge: const Duration(minutes: 4),
      ),
    );
    return PostgresDatabaseStore._(pool, showDemoProfiles);
  }

  @override
  Future<void> close() => _pool.close();

  @override
  Future<void> initDb() async {
    await _pool.runTx((tx) async {
      await tx.execute('''
        CREATE TABLE IF NOT EXISTS users (
          id SERIAL PRIMARY KEY,
          email VARCHAR(255) NOT NULL UNIQUE,
          password_hash VARCHAR(255) NOT NULL,
          role VARCHAR(20) NOT NULL DEFAULT 'parent',
          full_name VARCHAR(100),
          phone VARCHAR(30),
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        )
      ''');
      await tx.execute(
        'ALTER TABLE users ADD COLUMN IF NOT EXISTS full_name VARCHAR(100)',
      );
      await tx.execute(
        'ALTER TABLE users ADD COLUMN IF NOT EXISTS phone VARCHAR(30)',
      );
      await tx.execute(
        'ALTER TABLE users ADD COLUMN IF NOT EXISTS google_linked BOOLEAN NOT NULL DEFAULT FALSE',
      );
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_users_email ON users (email)',
      );

      await tx.execute('''
        CREATE TABLE IF NOT EXISTS child_profiles (
          id SERIAL PRIMARY KEY,
          participant_code VARCHAR(50) NOT NULL UNIQUE,
          age_years INTEGER,
          gender VARCHAR(30),
          grade VARCHAR(30),
          owner_id INTEGER REFERENCES users(id),
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        )
      ''');
      await tx.execute(
        'ALTER TABLE child_profiles ADD COLUMN IF NOT EXISTS owner_id INTEGER REFERENCES users(id)',
      );
      await tx.execute(
        'ALTER TABLE child_profiles ADD COLUMN IF NOT EXISTS gender VARCHAR(30)',
      );
      await tx.execute(
        'ALTER TABLE child_profiles ADD COLUMN IF NOT EXISTS grade VARCHAR(30)',
      );
      await tx.execute(
        'ALTER TABLE child_profiles ADD COLUMN IF NOT EXISTS audio_consent_at TIMESTAMPTZ',
      );
      await tx.execute(
        'ALTER TABLE child_profiles ADD COLUMN IF NOT EXISTS photo_consent_at TIMESTAMPTZ',
      );
      await tx.execute(
        'ALTER TABLE child_profiles ADD COLUMN IF NOT EXISTS transcript_consent_at TIMESTAMPTZ',
      );
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_child_profiles_participant_code ON child_profiles (participant_code)',
      );
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_child_profiles_owner_id ON child_profiles (owner_id)',
      );

      await tx.execute('''
        CREATE TABLE IF NOT EXISTS assessments (
          id SERIAL PRIMARY KEY,
          child_id INTEGER NOT NULL REFERENCES child_profiles(id),
          user_id INTEGER REFERENCES users(id),
          assessment_type VARCHAR(50) NOT NULL DEFAULT '$assessmentTypeScreening',
          status VARCHAR(30) NOT NULL DEFAULT '$assessmentInProgress',
          age_group VARCHAR(10),
          session VARCHAR(10),
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          updated_at TIMESTAMPTZ DEFAULT NOW(),
          completed_at TIMESTAMPTZ,
          inference_status VARCHAR(20),
          inference_error VARCHAR(500)
        )
      ''');
      await tx.execute(
        'ALTER TABLE assessments ADD COLUMN IF NOT EXISTS user_id INTEGER REFERENCES users(id)',
      );
      await tx.execute(
        'ALTER TABLE assessments ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ',
      );
      await tx.execute(
        'ALTER TABLE assessments ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ',
      );
      await tx.execute(
        'ALTER TABLE assessments ADD COLUMN IF NOT EXISTS inference_status VARCHAR(20)',
      );
      await tx.execute(
        'ALTER TABLE assessments ADD COLUMN IF NOT EXISTS inference_error VARCHAR(500)',
      );
      await tx.execute(
        'ALTER TABLE assessments ADD COLUMN IF NOT EXISTS age_group VARCHAR(10)',
      );
      await tx.execute(
        'ALTER TABLE assessments ADD COLUMN IF NOT EXISTS session VARCHAR(10)',
      );
      await tx.execute(
        'ALTER TABLE assessments ADD COLUMN IF NOT EXISTS features_extracted_at TIMESTAMPTZ',
      );
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_assessments_child_id ON assessments (child_id)',
      );
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_assessments_user_id ON assessments (user_id)',
      );

      await tx.execute('''
        CREATE TABLE IF NOT EXISTS activity_statuses (
          id SERIAL PRIMARY KEY,
          assessment_id INTEGER NOT NULL REFERENCES assessments(id) ON DELETE CASCADE,
          activity_key VARCHAR(50) NOT NULL,
          status VARCHAR(30) NOT NULL DEFAULT '$activityNotStarted',
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          CONSTRAINT uq_activity_status_assessment_key UNIQUE (assessment_id, activity_key)
        )
      ''');
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_activity_statuses_assessment_id ON activity_statuses (assessment_id)',
      );

      await tx.execute('''
        CREATE TABLE IF NOT EXISTS screening_results (
          id SERIAL PRIMARY KEY,
          assessment_id INTEGER NOT NULL UNIQUE REFERENCES assessments(id) ON DELETE CASCADE,
          model_version VARCHAR(50),
          result_category VARCHAR(50),
          confidence_score DOUBLE PRECISION,
          modality_scores JSONB,
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        )
      ''');
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_screening_results_assessment_id ON screening_results (assessment_id)',
      );

      await tx.execute('''
        CREATE TABLE IF NOT EXISTS item_responses (
          id SERIAL PRIMARY KEY,
          assessment_id INTEGER NOT NULL REFERENCES assessments(id) ON DELETE CASCADE,
          activity_key VARCHAR(50) NOT NULL,
          item_id VARCHAR(80) NOT NULL,
          response VARCHAR(200),
          mark VARCHAR(20),
          remarks TEXT,
          duration_ms INTEGER,
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          CONSTRAINT uq_item_response_assessment_item UNIQUE (assessment_id, item_id)
        )
      ''');
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_item_responses_assessment_id ON item_responses (assessment_id)',
      );

      await tx.execute('''
        CREATE TABLE IF NOT EXISTS audio_recordings (
          id SERIAL PRIMARY KEY,
          assessment_id INTEGER NOT NULL REFERENCES assessments(id) ON DELETE CASCADE,
          activity_key VARCHAR(50) NOT NULL,
          file_path VARCHAR(500) NOT NULL,
          content_type VARCHAR(50) NOT NULL DEFAULT 'audio/wav',
          size_bytes INTEGER NOT NULL,
          duration_ms INTEGER,
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          CONSTRAINT uq_audio_recording_assessment_key UNIQUE (assessment_id, activity_key)
        )
      ''');
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_audio_recordings_assessment_id ON audio_recordings (assessment_id)',
      );
      await tx.execute(
        'ALTER TABLE audio_recordings ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ',
      );
      // The words heard, as JSON text: [{"word": ..., "confidence": ...}].
      await tx.execute(
        'ALTER TABLE audio_recordings ADD COLUMN IF NOT EXISTS transcript TEXT',
      );

      // The pictures themselves are kept in the database, one per task.
      await tx.execute('''
        CREATE TABLE IF NOT EXISTS handwriting_photos (
          assessment_id INTEGER NOT NULL REFERENCES assessments(id) ON DELETE CASCADE,
          item_id VARCHAR(100) NOT NULL,
          image BYTEA NOT NULL,
          size_bytes INTEGER NOT NULL,
          updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          PRIMARY KEY (assessment_id, item_id)
        )
      ''');

      await tx.execute('''
        CREATE TABLE IF NOT EXISTS child_invites (
          code_hash VARCHAR(64) PRIMARY KEY,
          child_id INTEGER NOT NULL REFERENCES child_profiles(id),
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          expires_at TIMESTAMPTZ NOT NULL,
          used_by INTEGER REFERENCES users(id),
          used_at TIMESTAMPTZ
        )
      ''');
      await tx.execute('''
        CREATE TABLE IF NOT EXISTS child_access (
          child_id INTEGER NOT NULL REFERENCES child_profiles(id),
          assessor_id INTEGER NOT NULL REFERENCES users(id),
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
          PRIMARY KEY (child_id, assessor_id)
        )
      ''');

      await tx.execute('''
        CREATE TABLE IF NOT EXISTS adaptive_tests (
          id SERIAL PRIMARY KEY,
          child_id INTEGER NOT NULL REFERENCES child_profiles(id),
          user_id INTEGER NOT NULL REFERENCES users(id),
          skill VARCHAR(20) NOT NULL,
          start_level INTEGER NOT NULL,
          end_level INTEGER NOT NULL,
          answers TEXT NOT NULL,
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        )
      ''');
      await tx.execute(
        'CREATE INDEX IF NOT EXISTS ix_adaptive_tests_child_id ON adaptive_tests (child_id)',
      );
      await tx.execute(
        'ALTER TABLE adaptive_tests '
        'ADD COLUMN IF NOT EXISTS training BOOLEAN NOT NULL DEFAULT FALSE',
      );

      // Legacy normalization matching the original schema upgrades.
      await tx.execute(
        Sql.named(
            "UPDATE assessments SET status = @status WHERE status = 'pending'"),
        parameters: {'status': assessmentInProgress},
      );
      await tx.execute(
        Sql.named(
          'UPDATE assessments SET inference_status = @done '
          'WHERE inference_status IS NULL '
          'AND id IN (SELECT assessment_id FROM screening_results)',
        ),
        parameters: {'done': inferenceCompleted},
      );

      // Idempotent seeding of the 4 demo profiles.
      for (final profile in showDemoProfiles ? demoProfiles : const []) {
        await tx.execute(
          Sql.named(
            'INSERT INTO child_profiles (participant_code, age_years) '
            'VALUES (@code, @age) '
            'ON CONFLICT (participant_code) DO NOTHING',
          ),
          parameters: {
            'code': profile.participantCode,
            'age': profile.ageYears,
          },
        );
      }
    });

    // Only for reading in the Neon console, so a problem here must not stop
    // the server.
    try {
      await _pool.runTx((tx) async {
        for (final statement in overviewStatements) {
          await tx.execute(statement);
        }
      });
    } on Exception catch (error) {
      stderr.writeln('Overview views were not updated: $error');
    }
  }

  static bool _isUniqueViolation(Object error) =>
      error is ServerException && error.code == '23505';

  static DateTime _asDateTime(Object? value) {
    if (value is DateTime) return value.toUtc();
    if (value is String) return DateTime.parse(value).toUtc();
    throw StateError('Expected DateTime column value, got $value');
  }

  static DateTime? _asOptionalDateTime(Object? value) {
    if (value == null) return null;
    return _asDateTime(value);
  }

  static Map<String, double>? _asModalityScores(Object? raw) {
    if (raw == null) return null;
    final Object? decoded = raw is String ? jsonDecode(raw) : raw;
    if (decoded is! Map) return null;
    return {
      for (final entry in decoded.entries)
        entry.key.toString(): (entry.value as num).toDouble(),
    };
  }

  static UserRecord _mapUser(Map<String, dynamic> row) => UserRecord(
        id: row['id'] as int,
        email: row['email'] as String,
        passwordHash: row['password_hash'] as String,
        role: row['role'] as String,
        fullName: row['full_name'] as String?,
        phone: row['phone'] as String?,
        createdAt: _asDateTime(row['created_at']),
        googleLinked: row['google_linked'] == true,
      );

  static ChildProfileRecord _mapChild(Map<String, dynamic> row) =>
      ChildProfileRecord(
        id: row['id'] as int,
        participantCode: row['participant_code'] as String,
        ageYears: row['age_years'] as int?,
        gender: row['gender'] as String?,
        grade: row['grade'] as String?,
        ownerId: row['owner_id'] as int?,
        createdAt: _asDateTime(row['created_at']),
        audioConsentAt: row['audio_consent_at'] == null
            ? null
            : _asDateTime(row['audio_consent_at']),
        photoConsentAt: _asOptionalDateTime(row['photo_consent_at']),
        transcriptConsentAt: _asOptionalDateTime(row['transcript_consent_at']),
      );

  static ActivityStatusRecord _mapActivity(Map<String, dynamic> row) =>
      ActivityStatusRecord(
        id: row['id'] as int,
        assessmentId: row['assessment_id'] as int,
        activityKey: row['activity_key'] as String,
        status: row['status'] as String,
        createdAt: _asDateTime(row['created_at']),
        updatedAt: _asDateTime(row['updated_at']),
      );

  static ScreeningResultRecord _mapResult(Map<String, dynamic> row) =>
      ScreeningResultRecord(
        id: row['id'] as int,
        assessmentId: row['assessment_id'] as int,
        modelVersion: row['model_version'] as String?,
        resultCategory: row['result_category'] as String?,
        confidenceScore: (row['confidence_score'] as num?)?.toDouble(),
        modalityScores: _asModalityScores(row['modality_scores']),
        createdAt: _asDateTime(row['created_at']),
      );

  static ItemResponseRecord _mapResponse(Map<String, dynamic> row) =>
      ItemResponseRecord(
        id: row['id'] as int,
        assessmentId: row['assessment_id'] as int,
        activityKey: row['activity_key'] as String,
        itemId: row['item_id'] as String,
        response: row['response'] as String?,
        mark: row['mark'] as String?,
        remarks: row['remarks'] as String?,
        durationMs: row['duration_ms'] as int?,
        createdAt: _asDateTime(row['created_at']),
        updatedAt: _asDateTime(row['updated_at']),
      );

  static List<HeardWord>? _asTranscript(Object? json) => json == null
      ? null
      : [
          for (final w in (jsonDecode(json as String) as List).cast<Map>())
            (
              word: w['word'] as String,
              confidence: (w['confidence'] as num).toDouble(),
            ),
        ];

  static AudioRecordingRecord _mapRecording(Map<String, dynamic> row) =>
      AudioRecordingRecord(
        id: row['id'] as int,
        assessmentId: row['assessment_id'] as int,
        activityKey: row['activity_key'] as String,
        filePath: row['file_path'] as String,
        contentType: row['content_type'] as String,
        sizeBytes: row['size_bytes'] as int,
        durationMs: row['duration_ms'] as int?,
        deletedAt: _asOptionalDateTime(row['deleted_at']),
        transcript: _asTranscript(row['transcript']),
        createdAt: _asDateTime(row['created_at']),
        updatedAt: _asDateTime(row['updated_at']),
      );

  static const String _responseColumns =
      'id, assessment_id, activity_key, item_id, response, mark, remarks, '
      'duration_ms, created_at, updated_at';

  static const String _recordingColumns =
      'id, assessment_id, activity_key, file_path, content_type, size_bytes, '
      'duration_ms, deleted_at, transcript, created_at, updated_at';

  @override
  Future<UserRecord> createUser({
    required String email,
    required String passwordHash,
    required String role,
    String? fullName,
    String? phone,
  }) async {
    try {
      final result = await _pool.execute(
        Sql.named(
          'INSERT INTO users (email, password_hash, role, full_name, phone) '
          'VALUES (@email, @passwordHash, @role, @fullName, @phone) '
          'RETURNING id, email, password_hash, role, full_name, phone, created_at',
        ),
        parameters: {
          'email': email,
          'passwordHash': passwordHash,
          'role': role,
          'fullName': fullName,
          'phone': phone,
        },
      );
      return _mapUser(result.single.toColumnMap());
    } catch (error) {
      if (_isUniqueViolation(error)) {
        throw const DuplicateRecordException(
          'An account with this email already exists',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> linkGoogle(int userId) async {
    await _pool.execute(
      Sql.named('UPDATE users SET google_linked = TRUE WHERE id = @id'),
      parameters: {'id': userId},
    );
  }

  @override
  Future<UserRecord> updateUser(
    int userId, {
    required String fullName,
    required String? phone,
  }) async {
    await _pool.execute(
      Sql.named(
        'UPDATE users SET full_name = @name, phone = @phone WHERE id = @id',
      ),
      parameters: {'id': userId, 'name': fullName, 'phone': phone},
    );
    return (await findUserById(userId))!;
  }

  @override
  Future<void> setPasswordHash(int userId, String passwordHash) async {
    await _pool.execute(
      Sql.named('UPDATE users SET password_hash = @hash WHERE id = @id'),
      parameters: {'id': userId, 'hash': passwordHash},
    );
  }

  @override
  Future<UserRecord?> findUserByEmail(String email) async {
    final result = await _pool.execute(
      Sql.named(
        'SELECT id, email, password_hash, role, full_name, phone, created_at, google_linked '
        'FROM users WHERE email = @email LIMIT 1',
      ),
      parameters: {'email': email},
    );
    if (result.isEmpty) return null;
    return _mapUser(result.single.toColumnMap());
  }

  @override
  Future<UserRecord?> findUserById(int userId) async {
    final result = await _pool.execute(
      Sql.named(
        'SELECT id, email, password_hash, role, full_name, phone, created_at, google_linked '
        'FROM users WHERE id = @id LIMIT 1',
      ),
      parameters: {'id': userId},
    );
    if (result.isEmpty) return null;
    return _mapUser(result.single.toColumnMap());
  }

  @override
  Future<ChildProfileRecord> createChild({
    required String participantCode,
    int? ageYears,
    String? gender,
    String? grade,
    required int ownerId,
    DateTime? audioConsentAt,
    DateTime? photoConsentAt,
    DateTime? transcriptConsentAt,
  }) async {
    try {
      final result = await _pool.execute(
        Sql.named(
          'INSERT INTO child_profiles (participant_code, age_years, gender, grade, owner_id, audio_consent_at, photo_consent_at, transcript_consent_at) '
          'VALUES (@code, @age, @gender, @grade, @ownerId, @consent, @photoConsent, @transcriptConsent) '
          'RETURNING id, participant_code, age_years, gender, grade, owner_id, created_at, audio_consent_at, photo_consent_at, transcript_consent_at',
        ),
        parameters: {
          'code': participantCode,
          'age': ageYears,
          'gender': gender,
          'grade': grade,
          'ownerId': ownerId,
          'consent': audioConsentAt,
          'photoConsent': photoConsentAt,
          'transcriptConsent': transcriptConsentAt,
        },
      );
      return _mapChild(result.single.toColumnMap());
    } catch (error) {
      if (_isUniqueViolation(error)) {
        throw const DuplicateRecordException('Participant code already exists');
      }
      rethrow;
    }
  }

  @override
  Future<ChildProfileRecord> setAudioConsent(
    int childId,
    DateTime? audioConsentAt,
  ) =>
      _setConsent(childId, 'audio_consent_at', audioConsentAt);

  @override
  Future<ChildProfileRecord> setPhotoConsent(
    int childId,
    DateTime? photoConsentAt,
  ) =>
      _setConsent(childId, 'photo_consent_at', photoConsentAt);

  @override
  Future<ChildProfileRecord> setTranscriptConsent(
    int childId,
    DateTime? transcriptConsentAt,
  ) =>
      _setConsent(childId, 'transcript_consent_at', transcriptConsentAt);

  /// [column] is one of the three fixed names above, never user input.
  Future<ChildProfileRecord> _setConsent(
    int childId,
    String column,
    DateTime? consentAt,
  ) async {
    final result = await _pool.execute(
      Sql.named(
        'UPDATE child_profiles SET $column = @consent '
        'WHERE id = @childId '
        'RETURNING id, participant_code, age_years, gender, grade, owner_id, created_at, audio_consent_at, photo_consent_at, transcript_consent_at',
      ),
      parameters: {'childId': childId, 'consent': consentAt},
    );
    return _mapChild(result.single.toColumnMap());
  }

  @override
  Future<List<String>> deleteChildData(int childId) {
    return _pool.runTx((tx) async {
      const ids = '(SELECT id FROM assessments WHERE child_id = @childId)';
      final params = {'childId': childId};
      final files = await tx.execute(
        Sql.named(
          'SELECT file_path FROM audio_recordings '
          'WHERE deleted_at IS NULL AND assessment_id IN $ids',
        ),
        parameters: params,
      );
      final paths = [for (final r in files) r[0] as String];
      for (final table in [
        'audio_recordings',
        'handwriting_photos',
        'item_responses',
        'screening_results',
        'activity_statuses',
      ]) {
        await tx.execute(
          Sql.named('DELETE FROM $table WHERE assessment_id IN $ids'),
          parameters: params,
        );
      }
      for (final table in [
        'assessments',
        'adaptive_tests',
        'child_invites',
        'child_access',
      ]) {
        await tx.execute(
          Sql.named('DELETE FROM $table WHERE child_id = @childId'),
          parameters: params,
        );
      }
      await tx.execute(
        Sql.named('DELETE FROM child_profiles WHERE id = @childId'),
        parameters: params,
      );
      return paths;
    });
  }

  @override
  Future<void> createInvite({
    required int childId,
    required String codeHash,
    required DateTime expiresAt,
  }) async {
    await _pool.execute(
      Sql.named(
        'INSERT INTO child_invites (code_hash, child_id, expires_at) '
        'VALUES (@codeHash, @childId, @expiresAt)',
      ),
      parameters: {
        'codeHash': codeHash,
        'childId': childId,
        'expiresAt': expiresAt,
      },
    );
  }

  @override
  Future<int?> acceptInvite({
    required String codeHash,
    required int assessorId,
  }) {
    return _pool.runTx((tx) async {
      final used = await tx.execute(
        Sql.named(
          'UPDATE child_invites SET used_by = @assessorId, used_at = NOW() '
          'WHERE code_hash = @codeHash AND used_at IS NULL '
          'AND expires_at > NOW() RETURNING child_id',
        ),
        parameters: {'codeHash': codeHash, 'assessorId': assessorId},
      );
      if (used.isEmpty) return null;
      final childId = used.single[0] as int;
      await tx.execute(
        Sql.named(
          'INSERT INTO child_access (child_id, assessor_id) '
          'VALUES (@childId, @assessorId) ON CONFLICT DO NOTHING',
        ),
        parameters: {'childId': childId, 'assessorId': assessorId},
      );
      return childId;
    });
  }

  @override
  Future<List<UserRecord>> listAssessors(int childId) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT u.id FROM child_access c JOIN users u ON u.id = c.assessor_id '
        'WHERE c.child_id = @childId ORDER BY u.id',
      ),
      parameters: {'childId': childId},
    );
    return [
      for (final row in rows) (await findUserById(row[0] as int))!,
    ];
  }

  @override
  Future<void> removeAssessor(int childId, int assessorId) async {
    await _pool.execute(
      Sql.named(
        'DELETE FROM child_access '
        'WHERE child_id = @childId AND assessor_id = @assessorId',
      ),
      parameters: {'childId': childId, 'assessorId': assessorId},
    );
  }

  /// Children the account was invited to.
  static const String _granted =
      'SELECT child_id FROM child_access WHERE assessor_id = @userId';

  /// Condition on an `assessments` row the account may read.
  static const String _canRead =
      '(child_id IN (SELECT id FROM child_profiles WHERE owner_id = @userId) '
      'OR (user_id = @userId AND child_id IN ($_writableChildren)))';

  /// Children the account owns, was invited to, or (demo) may always use.
  static const String _writableChildren =
      'SELECT id FROM child_profiles WHERE owner_id = @userId '
      'OR (owner_id IS NULL AND participant_code = ANY(@demoCodes)) '
      'OR id IN ($_granted)';

  Map<String, dynamic> _readerParams(int userId) => {
        'userId': userId,
        'demoCodes': TypedValue(Type.textArray, _demoCodes),
      };

  @override
  Future<List<ChildProfileRecord>> listAccessibleChildren(int userId) async {
    final result = await _pool.execute(
      Sql.named(
        'SELECT id, participant_code, age_years, gender, grade, owner_id, created_at, audio_consent_at, photo_consent_at, transcript_consent_at '
        'FROM child_profiles '
        'WHERE owner_id = @userId '
        'OR (owner_id IS NULL AND participant_code = ANY(@demoCodes)) '
        'OR id IN ($_granted) '
        'ORDER BY id ASC',
      ),
      parameters: {
        'userId': userId,
        'demoCodes': TypedValue(Type.textArray, _demoCodes),
      },
    );
    return [for (final row in result) _mapChild(row.toColumnMap())];
  }

  @override
  Future<ChildProfileRecord?> findAccessibleChild(
    int userId,
    int childId,
  ) async {
    final result = await _pool.execute(
      Sql.named(
        'SELECT id, participant_code, age_years, gender, grade, owner_id, created_at, audio_consent_at, photo_consent_at, transcript_consent_at '
        'FROM child_profiles '
        'WHERE id = @childId AND ('
        '  owner_id = @userId '
        '  OR (owner_id IS NULL AND participant_code = ANY(@demoCodes))'
        '  OR id IN ($_granted)'
        ') LIMIT 1',
      ),
      parameters: {
        'childId': childId,
        'userId': userId,
        'demoCodes': TypedValue(Type.textArray, _demoCodes),
      },
    );
    if (result.isEmpty) return null;
    return _mapChild(result.single.toColumnMap());
  }

  @override
  Future<ChildProfileRecord?> findChildById(int childId) async {
    final result = await _pool.execute(
      Sql.named(
        'SELECT id, participant_code, age_years, gender, grade, owner_id, created_at, audio_consent_at, photo_consent_at, transcript_consent_at '
        'FROM child_profiles WHERE id = @childId LIMIT 1',
      ),
      parameters: {'childId': childId},
    );
    if (result.isEmpty) return null;
    return _mapChild(result.single.toColumnMap());
  }

  Future<List<AssessmentRecord>> _hydrateAssessments(
    Session session,
    Result rows,
  ) async {
    if (rows.isEmpty) return const [];
    final rowMaps = [for (final r in rows) r.toColumnMap()];
    final ids = [for (final m in rowMaps) m['id'] as int];

    final activityRows = await session.execute(
      Sql.named(
        'SELECT id, assessment_id, activity_key, status, created_at, updated_at '
        'FROM activity_statuses '
        'WHERE assessment_id = ANY(@ids) '
        'ORDER BY id ASC',
      ),
      parameters: {'ids': TypedValue(Type.integerArray, ids)},
    );
    final activitiesByAssessment = <int, List<ActivityStatusRecord>>{};
    for (final row in activityRows) {
      final activity = _mapActivity(row.toColumnMap());
      activitiesByAssessment
          .putIfAbsent(activity.assessmentId, () => [])
          .add(activity);
    }

    final resultRows = await session.execute(
      Sql.named(
        'SELECT id, assessment_id, model_version, result_category, '
        'confidence_score, modality_scores, created_at '
        'FROM screening_results '
        'WHERE assessment_id = ANY(@ids)',
      ),
      parameters: {'ids': TypedValue(Type.integerArray, ids)},
    );
    final resultsByAssessment = <int, ScreeningResultRecord>{};
    for (final row in resultRows) {
      final screeningResult = _mapResult(row.toColumnMap());
      resultsByAssessment[screeningResult.assessmentId] = screeningResult;
    }

    return [
      for (final m in rowMaps)
        AssessmentRecord(
          id: m['id'] as int,
          childId: m['child_id'] as int,
          userId: m['user_id'] as int?,
          assessmentType: m['assessment_type'] as String,
          status: m['status'] as String,
          ageGroup: m['age_group'] as String?,
          session: m['session'] as String?,
          createdAt: _asDateTime(m['created_at']),
          updatedAt: _asOptionalDateTime(m['updated_at']),
          completedAt: _asOptionalDateTime(m['completed_at']),
          inferenceStatus: m['inference_status'] as String?,
          inferenceError: m['inference_error'] as String?,
          featuresExtractedAt: _asOptionalDateTime(m['features_extracted_at']),
          activities: activitiesByAssessment[m['id'] as int] ?? const [],
          result: resultsByAssessment[m['id'] as int],
        ),
    ];
  }

  @override
  Future<({AssessmentRecord assessment, bool created})>
      startOrResumeAssessment({
    required int userId,
    required int childId,
    required String assessmentType,
    required String ageGroup,
    required String session,
  }) async {
    return _pool.runTx((tx) async {
      final existing = await tx.execute(
        Sql.named(
          'SELECT id, child_id, user_id, assessment_type, status, age_group, session, '
          'created_at, updated_at, completed_at, inference_status, inference_error, features_extracted_at '
          'FROM assessments '
          'WHERE user_id = @userId AND child_id = @childId '
          'AND assessment_type = @type AND status = @status '
          'ORDER BY id DESC LIMIT 1',
        ),
        parameters: {
          'userId': userId,
          'childId': childId,
          'type': assessmentType,
          'status': assessmentInProgress,
        },
      );
      if (existing.isNotEmpty) {
        final hydrated = await _hydrateAssessments(tx, existing);
        return (assessment: hydrated.single, created: false);
      }

      final inserted = await tx.execute(
        Sql.named(
          'INSERT INTO assessments '
          '(child_id, user_id, assessment_type, status, age_group, session) '
          'VALUES (@childId, @userId, @type, @status, @ageGroup, @session) '
          'RETURNING id, child_id, user_id, assessment_type, status, age_group, session, '
          'created_at, updated_at, completed_at, inference_status, inference_error, features_extracted_at',
        ),
        parameters: {
          'childId': childId,
          'userId': userId,
          'type': assessmentType,
          'status': assessmentInProgress,
          'ageGroup': ageGroup,
          'session': session,
        },
      );
      final hydrated = await _hydrateAssessments(tx, inserted);
      return (assessment: hydrated.single, created: true);
    });
  }

  static AdaptiveTestRecord _mapAdaptive(Map<String, dynamic> row) =>
      AdaptiveTestRecord(
        id: row['id'] as int,
        childId: row['child_id'] as int,
        userId: row['user_id'] as int,
        skill: row['skill'] as String,
        startLevel: row['start_level'] as int,
        endLevel: row['end_level'] as int,
        answers: [
          for (final a in (jsonDecode(row['answers'] as String) as List)
              .cast<Map<String, dynamic>>())
            (
              level: a['level'] as int,
              ask: a['ask'] as String,
              correct: a['correct'] as bool,
            ),
        ],
        training: row['training'] as bool,
        createdAt: _asDateTime(row['created_at']),
      );

  static const String _adaptiveColumns =
      'id, child_id, user_id, skill, start_level, end_level, answers, '
      'training, created_at';

  @override
  Future<List<AdaptiveTestRecord>> listAdaptiveTests(
    int userId, {
    int? childId,
  }) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT $_adaptiveColumns FROM adaptive_tests WHERE $_canRead '
        '${childId == null ? '' : 'AND child_id = @childId '}ORDER BY id ASC',
      ),
      parameters: {
        ..._readerParams(userId),
        if (childId != null) 'childId': childId,
      },
    );
    return [for (final row in rows) _mapAdaptive(row.toColumnMap())];
  }

  @override
  Future<AdaptiveTestRecord> saveAdaptiveTest({
    required int childId,
    required int userId,
    required String skill,
    required int startLevel,
    required int endLevel,
    required List<AdaptiveAnswer> answers,
    bool training = false,
  }) async {
    final rows = await _pool.execute(
      Sql.named(
        'INSERT INTO adaptive_tests '
        '(child_id, user_id, skill, start_level, end_level, answers, training) '
        'VALUES (@childId, @userId, @skill, @start, @end, @answers, '
        '@training) '
        'RETURNING $_adaptiveColumns',
      ),
      parameters: {
        'childId': childId,
        'userId': userId,
        'skill': skill,
        'start': startLevel,
        'end': endLevel,
        'training': training,
        'answers': jsonEncode([
          for (final a in answers)
            {'level': a.level, 'ask': a.ask, 'correct': a.correct},
        ]),
      },
    );
    return _mapAdaptive(rows.single.toColumnMap());
  }

  @override
  Future<List<AssessmentRecord>> listOwnedAssessments(
    int userId, {
    int? childId,
    String? status,
  }) async {
    final conditions = <String>[_canRead];
    final params = _readerParams(userId);
    if (childId != null) {
      conditions.add('child_id = @childId');
      params['childId'] = childId;
    }
    if (status != null) {
      conditions.add('status = @status');
      params['status'] = status;
    }

    final rows = await _pool.execute(
      Sql.named(
        'SELECT id, child_id, user_id, assessment_type, status, age_group, session, '
        'created_at, updated_at, completed_at, inference_status, inference_error, features_extracted_at '
        'FROM assessments WHERE ${conditions.join(' AND ')} '
        'ORDER BY id ASC',
      ),
      parameters: params,
    );
    return _hydrateAssessments(_pool, rows);
  }

  @override
  Future<AssessmentRecord?> findOwnedAssessment(
    int userId,
    int assessmentId,
  ) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT id, child_id, user_id, assessment_type, status, age_group, session, '
        'created_at, updated_at, completed_at, inference_status, inference_error, features_extracted_at '
        'FROM assessments WHERE id = @id AND user_id = @userId '
        'AND child_id IN ($_writableChildren) LIMIT 1',
      ),
      parameters: {'id': assessmentId, ..._readerParams(userId)},
    );
    final list = await _hydrateAssessments(_pool, rows);
    return list.isEmpty ? null : list.single;
  }

  @override
  Future<AssessmentRecord?> findVisibleAssessment(
    int userId,
    int assessmentId,
  ) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT id, child_id, user_id, assessment_type, status, age_group, session, '
        'created_at, updated_at, completed_at, inference_status, inference_error, features_extracted_at '
        'FROM assessments WHERE id = @id AND $_canRead LIMIT 1',
      ),
      parameters: {'id': assessmentId, ..._readerParams(userId)},
    );
    final list = await _hydrateAssessments(_pool, rows);
    return list.isEmpty ? null : list.single;
  }

  @override
  Future<AssessmentRecord> updateAssessmentStatus({
    required int assessmentId,
    required String status,
    bool setCompletedAt = false,
  }) async {
    final rows = await _pool.execute(
      Sql.named(
        'UPDATE assessments SET '
        'status = @status, '
        'updated_at = NOW(), '
        'completed_at = ${setCompletedAt ? 'NOW()' : 'completed_at'} '
        'WHERE id = @id '
        'RETURNING id, child_id, user_id, assessment_type, status, age_group, session, '
        'created_at, updated_at, completed_at, inference_status, inference_error, features_extracted_at',
      ),
      parameters: {'id': assessmentId, 'status': status},
    );
    final list = await _hydrateAssessments(_pool, rows);
    return list.single;
  }

  @override
  Future<void> setInferenceState({
    required int assessmentId,
    required String inferenceStatus,
    String? inferenceError,
  }) async {
    await _pool.execute(
      Sql.named(
        'UPDATE assessments '
        'SET inference_status = @status, inference_error = @error '
        'WHERE id = @id',
      ),
      parameters: {
        'id': assessmentId,
        'status': inferenceStatus,
        'error': inferenceError,
      },
    );
  }

  @override
  Future<ActivityStatusRecord> upsertActivityStatus({
    required int assessmentId,
    required String activityKey,
    required String status,
  }) async {
    return _pool.runTx((tx) async {
      final rows = await tx.execute(
        Sql.named(
          'INSERT INTO activity_statuses (assessment_id, activity_key, status) '
          'VALUES (@assessmentId, @activityKey, @status) '
          'ON CONFLICT (assessment_id, activity_key) '
          'DO UPDATE SET status = EXCLUDED.status, updated_at = NOW() '
          'RETURNING id, assessment_id, activity_key, status, created_at, updated_at',
        ),
        parameters: {
          'assessmentId': assessmentId,
          'activityKey': activityKey,
          'status': status,
        },
      );
      await tx.execute(
        Sql.named('UPDATE assessments SET updated_at = NOW() WHERE id = @id'),
        parameters: {'id': assessmentId},
      );
      return _mapActivity(rows.single.toColumnMap());
    });
  }

  @override
  Future<List<ActivityStatusRecord>> listActivityStatuses(
    int assessmentId,
  ) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT id, assessment_id, activity_key, status, created_at, updated_at '
        'FROM activity_statuses WHERE assessment_id = @id ORDER BY id ASC',
      ),
      parameters: {'id': assessmentId},
    );
    return [for (final r in rows) _mapActivity(r.toColumnMap())];
  }

  /// Saving data for a module moves it from not started to in progress.
  /// Answers are saved in parallel, so the row may be created concurrently;
  /// ON CONFLICT makes that harmless.
  static Future<void> _markActivityStarted(
    Session session,
    int assessmentId,
    String activityKey,
  ) async {
    await session.execute(
      Sql.named(
        'INSERT INTO activity_statuses (assessment_id, activity_key, status) '
        'VALUES (@assessmentId, @activityKey, @inProgress) '
        'ON CONFLICT (assessment_id, activity_key) DO UPDATE '
        'SET status = EXCLUDED.status, updated_at = NOW() '
        'WHERE activity_statuses.status = @notStarted',
      ),
      parameters: {
        'assessmentId': assessmentId,
        'activityKey': activityKey,
        'inProgress': activityInProgress,
        'notStarted': activityNotStarted,
      },
    );
  }

  @override
  Future<List<ItemResponseRecord>> listResponses(int assessmentId) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT $_responseColumns FROM item_responses '
        'WHERE assessment_id = @id ORDER BY id ASC',
      ),
      parameters: {'id': assessmentId},
    );
    return [for (final r in rows) _mapResponse(r.toColumnMap())];
  }

  @override
  Future<ItemResponseRecord> saveResponse({
    required int assessmentId,
    required String itemId,
    required ItemResponseValues values,
  }) async {
    return _pool.runTx((tx) async {
      await _markActivityStarted(tx, assessmentId, values.activityKey);
      final rows = await tx.execute(
        Sql.named(
          'INSERT INTO item_responses '
          '(assessment_id, activity_key, item_id, response, mark, remarks, duration_ms) '
          'VALUES (@assessmentId, @activityKey, @itemId, @response, @mark, @remarks, @durationMs) '
          'ON CONFLICT (assessment_id, item_id) DO UPDATE SET '
          'response = EXCLUDED.response, mark = EXCLUDED.mark, '
          'remarks = EXCLUDED.remarks, duration_ms = EXCLUDED.duration_ms, '
          'updated_at = NOW() '
          'RETURNING $_responseColumns',
        ),
        parameters: {
          'assessmentId': assessmentId,
          'activityKey': values.activityKey,
          'itemId': itemId,
          'response': values.response,
          'mark': values.mark,
          'remarks': values.remarks,
          'durationMs': values.durationMs,
        },
      );
      return _mapResponse(rows.single.toColumnMap());
    });
  }

  static HandwritingPhotoRecord _mapPhoto(Map<String, dynamic> row) =>
      HandwritingPhotoRecord(
        assessmentId: row['assessment_id'] as int,
        itemId: row['item_id'] as String,
        sizeBytes: row['size_bytes'] as int,
        updatedAt: _asDateTime(row['updated_at']),
      );

  @override
  Future<List<HandwritingPhotoRecord>> listPhotos(int assessmentId) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT assessment_id, item_id, size_bytes, updated_at '
        'FROM handwriting_photos WHERE assessment_id = @id ORDER BY item_id',
      ),
      parameters: {'id': assessmentId},
    );
    return [for (final r in rows) _mapPhoto(r.toColumnMap())];
  }

  @override
  Future<Uint8List?> findPhoto(int assessmentId, String itemId) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT image FROM handwriting_photos '
        'WHERE assessment_id = @id AND item_id = @itemId',
      ),
      parameters: {'id': assessmentId, 'itemId': itemId},
    );
    return rows.isEmpty
        ? null
        : Uint8List.fromList(rows.single[0] as List<int>);
  }

  @override
  Future<HandwritingPhotoRecord> savePhoto({
    required int assessmentId,
    required String itemId,
    required Uint8List jpeg,
  }) =>
      _pool.runTx((tx) async {
        await _markActivityStarted(tx, assessmentId, 'handwriting');
        final rows = await tx.execute(
          Sql.named(
            'INSERT INTO handwriting_photos '
            '(assessment_id, item_id, image, size_bytes) '
            'VALUES (@id, @itemId, @image, @size) '
            'ON CONFLICT (assessment_id, item_id) DO UPDATE SET '
            'image = EXCLUDED.image, size_bytes = EXCLUDED.size_bytes, '
            'updated_at = NOW() '
            'RETURNING assessment_id, item_id, size_bytes, updated_at',
          ),
          parameters: {
            'id': assessmentId,
            'itemId': itemId,
            'image': TypedValue(Type.byteArray, jpeg),
            'size': jpeg.length,
          },
        );
        return _mapPhoto(rows.single.toColumnMap());
      });

  @override
  Future<void> deletePhoto(int assessmentId, String itemId) async {
    await _pool.execute(
      Sql.named(
        'DELETE FROM handwriting_photos '
        'WHERE assessment_id = @id AND item_id = @itemId',
      ),
      parameters: {'id': assessmentId, 'itemId': itemId},
    );
  }

  @override
  Future<List<AudioRecordingRecord>> listRecordings(int assessmentId) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT $_recordingColumns FROM audio_recordings '
        'WHERE assessment_id = @id ORDER BY id ASC',
      ),
      parameters: {'id': assessmentId},
    );
    return [for (final r in rows) _mapRecording(r.toColumnMap())];
  }

  @override
  Future<({AudioRecordingRecord recording, String? replacedPath})>
      saveRecording({
    required int assessmentId,
    required String activityKey,
    required String filePath,
    required int sizeBytes,
    required int durationMs,
  }) async {
    return _pool.runTx((tx) async {
      await _markActivityStarted(tx, assessmentId, activityKey);
      final previous = await tx.execute(
        Sql.named(
          'SELECT file_path FROM audio_recordings '
          'WHERE assessment_id = @assessmentId AND activity_key = @activityKey '
          'FOR UPDATE',
        ),
        parameters: {'assessmentId': assessmentId, 'activityKey': activityKey},
      );
      final previousPath =
          previous.isEmpty ? null : previous.single[0] as String;
      final rows = await tx.execute(
        Sql.named(
          'INSERT INTO audio_recordings '
          '(assessment_id, activity_key, file_path, content_type, size_bytes, duration_ms) '
          "VALUES (@assessmentId, @activityKey, @filePath, 'audio/wav', @sizeBytes, @durationMs) "
          'ON CONFLICT (assessment_id, activity_key) DO UPDATE SET '
          'file_path = EXCLUDED.file_path, content_type = EXCLUDED.content_type, '
          'size_bytes = EXCLUDED.size_bytes, duration_ms = EXCLUDED.duration_ms, '
          'deleted_at = NULL, transcript = NULL, updated_at = NOW() '
          'RETURNING $_recordingColumns',
        ),
        parameters: {
          'assessmentId': assessmentId,
          'activityKey': activityKey,
          'filePath': filePath,
          'sizeBytes': sizeBytes,
          'durationMs': durationMs,
        },
      );
      return (
        recording: _mapRecording(rows.single.toColumnMap()),
        replacedPath: previousPath != null && previousPath != filePath
            ? previousPath
            : null,
      );
    });
  }

  @override
  Future<AudioRecordingRecord?> saveTranscript(
    AudioRecordingRecord recording,
    List<HeardWord> words,
  ) async {
    final rows = await _pool.execute(
      Sql.named(
        'UPDATE audio_recordings SET transcript = @transcript '
        'WHERE id = @id AND updated_at = @updatedAt AND deleted_at IS NULL '
        'RETURNING $_recordingColumns',
      ),
      parameters: {
        'id': recording.id,
        'updatedAt': TypedValue(Type.timestampTz, recording.updatedAt),
        'transcript': jsonEncode(transcriptToJson(words)),
      },
    );
    return rows.isEmpty ? null : _mapRecording(rows.single.toColumnMap());
  }

  @override
  Future<List<int>> markFeaturesExtracted(List<int> assessmentIds) async {
    if (assessmentIds.isEmpty) return const [];
    final rows = await _pool.execute(
      Sql.named(
        'UPDATE assessments SET features_extracted_at = NOW() '
        'WHERE id = ANY(@ids) AND status = @completed '
        'AND features_extracted_at IS NULL RETURNING id',
      ),
      parameters: {
        'ids': TypedValue(Type.integerArray, assessmentIds),
        'completed': assessmentCompleted,
      },
    );
    return [for (final r in rows) r[0] as int]..sort();
  }

  @override
  Future<List<AudioRecordingRecord>> listPurgeableRecordings() async {
    final rows = await _pool.execute(
      'SELECT r.${_recordingColumns.replaceAll(', ', ', r.')} '
      'FROM audio_recordings r JOIN assessments a ON a.id = r.assessment_id '
      'WHERE r.deleted_at IS NULL AND a.features_extracted_at IS NOT NULL '
      'ORDER BY r.id ASC',
    );
    return [for (final r in rows) _mapRecording(r.toColumnMap())];
  }

  @override
  Future<void> markRecordingDeleted(int recordingId) async {
    await _pool.execute(
      Sql.named(
        'UPDATE audio_recordings SET deleted_at = NOW(), updated_at = NOW() '
        'WHERE id = @id',
      ),
      parameters: {'id': recordingId},
    );
  }

  @override
  Future<ScreeningResultRecord> saveResultAndCompleteInference({
    required int assessmentId,
    required ScreeningModelOutput output,
  }) async {
    try {
      return await _pool.runTx((tx) async {
        final resultRows = await tx.execute(
          Sql.named(
            'INSERT INTO screening_results '
            '(assessment_id, model_version, result_category, confidence_score, modality_scores) '
            'VALUES (@assessmentId, @modelVersion, @resultCategory, @confidenceScore, CAST(@modalityScores AS jsonb)) '
            'RETURNING id, assessment_id, model_version, result_category, confidence_score, modality_scores, created_at',
          ),
          parameters: {
            'assessmentId': assessmentId,
            'modelVersion': output.modelVersion,
            'resultCategory': output.resultCategory,
            'confidenceScore': output.confidenceScore,
            'modalityScores': output.modalityScores == null
                ? null
                : jsonEncode(output.modalityScores),
          },
        );
        await tx.execute(
          Sql.named(
            'UPDATE assessments '
            'SET inference_status = @status, inference_error = NULL '
            'WHERE id = @id',
          ),
          parameters: {'id': assessmentId, 'status': inferenceCompleted},
        );
        return _mapResult(resultRows.single.toColumnMap());
      });
    } catch (error) {
      if (_isUniqueViolation(error)) {
        throw const DuplicateRecordException(
          'A result already exists for this assessment',
        );
      }
      rethrow;
    }
  }

  @override
  Future<List<ScreeningResultRecord>> listOwnedResults(int userId) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT sr.id, sr.assessment_id, sr.model_version, sr.result_category, '
        'sr.confidence_score, sr.modality_scores, sr.created_at '
        'FROM screening_results sr '
        'JOIN assessments a ON a.id = sr.assessment_id '
        'WHERE a.id IN (SELECT id FROM assessments WHERE $_canRead) '
        'ORDER BY sr.id ASC',
      ),
      parameters: _readerParams(userId),
    );
    return [for (final r in rows) _mapResult(r.toColumnMap())];
  }

  @override
  Future<ScreeningResultRecord?> findOwnedResult(
    int userId,
    int resultId,
  ) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT sr.id, sr.assessment_id, sr.model_version, sr.result_category, '
        'sr.confidence_score, sr.modality_scores, sr.created_at '
        'FROM screening_results sr '
        'JOIN assessments a ON a.id = sr.assessment_id '
        'WHERE sr.id = @resultId '
        'AND a.id IN (SELECT id FROM assessments WHERE $_canRead) '
        'LIMIT 1',
      ),
      parameters: {'resultId': resultId, ..._readerParams(userId)},
    );
    if (rows.isEmpty) return null;
    return _mapResult(rows.single.toColumnMap());
  }
}
