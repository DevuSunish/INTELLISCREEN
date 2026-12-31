import 'dart:typed_data';

import '../core/constants.dart';
import '../core/speech_to_text.dart';
import '../models/models.dart';
import '../screening/adapter.dart';
import 'store.dart';

/// Isolated in-memory store for fast unit and HTTP endpoint tests.
class InMemoryDatabaseStore implements DatabaseStore {
  final List<UserRecord> _users = [];
  final List<ChildProfileRecord> _children = [];
  final List<_MutableAssessment> _assessments = [];
  final List<ActivityStatusRecord> _activities = [];
  final List<ScreeningResultRecord> _results = [];
  final List<ItemResponseRecord> _responses = [];
  final List<AudioRecordingRecord> _recordings = [];
  final Map<(int, String), (HandwritingPhotoRecord, Uint8List)> _photos = {};

  final List<AdaptiveTestRecord> _adaptive = [];

  /// Invitations by code hash, and (child id, assessor id) grants.
  final Map<String, ({int childId, DateTime expiresAt})> _invites = {};
  final Set<(int, int)> _access = {};

  int _userSeq = 0;
  int _childSeq = 0;
  int _assessmentSeq = 0;
  int _activitySeq = 0;
  int _resultSeq = 0;
  int _responseSeq = 0;
  int _recordingSeq = 0;

  @override
  Future<void> initDb() async {
    final existingCodes = {for (final c in _children) c.participantCode};
    for (final profile in demoProfiles) {
      if (!existingCodes.contains(profile.participantCode)) {
        _children.add(
          ChildProfileRecord(
            id: ++_childSeq,
            participantCode: profile.participantCode,
            ageYears: profile.ageYears,
            ownerId: null,
            createdAt: DateTime.now().toUtc(),
          ),
        );
      }
    }
  }

  @override
  Future<void> close() async {}

  @override
  Future<UserRecord> createUser({
    required String email,
    required String passwordHash,
    required String role,
    String? fullName,
    String? phone,
  }) async {
    if (_users.any((u) => u.email == email)) {
      throw const DuplicateRecordException(
        'An account with this email already exists',
      );
    }
    final user = UserRecord(
      id: ++_userSeq,
      email: email,
      passwordHash: passwordHash,
      role: role,
      fullName: fullName,
      phone: phone,
      createdAt: DateTime.now().toUtc(),
    );
    _users.add(user);
    return user;
  }

  @override
  Future<void> linkGoogle(int userId) async {
    _change(userId, (u) => (u.fullName, u.phone, u.passwordHash, true));
  }

  @override
  Future<UserRecord> updateUser(
    int userId, {
    required String fullName,
    required String? phone,
  }) async =>
      _change(
        userId,
        (u) => (fullName, phone, u.passwordHash, u.googleLinked),
      );

  @override
  Future<void> setPasswordHash(int userId, String passwordHash) async {
    _change(
      userId,
      (u) => (u.fullName, u.phone, passwordHash, u.googleLinked),
    );
  }

  UserRecord _change(
    int userId,
    (String?, String?, String, bool) Function(UserRecord u) to,
  ) {
    final i = _users.indexWhere((u) => u.id == userId);
    final u = _users[i];
    final (fullName, phone, passwordHash, googleLinked) = to(u);
    return _users[i] = UserRecord(
      id: u.id,
      email: u.email,
      passwordHash: passwordHash,
      role: u.role,
      fullName: fullName,
      phone: phone,
      createdAt: u.createdAt,
      googleLinked: googleLinked,
    );
  }

  @override
  Future<UserRecord?> findUserByEmail(String email) async {
    for (final user in _users) {
      if (user.email == email) return user;
    }
    return null;
  }

  @override
  Future<UserRecord?> findUserById(int userId) async {
    for (final user in _users) {
      if (user.id == userId) return user;
    }
    return null;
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
    if (_children.any((c) => c.participantCode == participantCode)) {
      throw const DuplicateRecordException('Participant code already exists');
    }
    final child = ChildProfileRecord(
      id: ++_childSeq,
      participantCode: participantCode,
      ageYears: ageYears,
      gender: gender,
      grade: grade,
      ownerId: ownerId,
      createdAt: DateTime.now().toUtc(),
      audioConsentAt: audioConsentAt,
      photoConsentAt: photoConsentAt,
      transcriptConsentAt: transcriptConsentAt,
    );
    _children.add(child);
    return child;
  }

  @override
  Future<ChildProfileRecord> setAudioConsent(
    int childId,
    DateTime? audioConsentAt,
  ) async =>
      _replaceConsent(childId,
          (c) => (audioConsentAt, c.photoConsentAt, c.transcriptConsentAt));

  @override
  Future<ChildProfileRecord> setPhotoConsent(
    int childId,
    DateTime? photoConsentAt,
  ) async =>
      _replaceConsent(childId,
          (c) => (c.audioConsentAt, photoConsentAt, c.transcriptConsentAt));

  @override
  Future<ChildProfileRecord> setTranscriptConsent(
    int childId,
    DateTime? transcriptConsentAt,
  ) async =>
      _replaceConsent(childId,
          (c) => (c.audioConsentAt, c.photoConsentAt, transcriptConsentAt));

  ChildProfileRecord _replaceConsent(
    int childId,
    (DateTime?, DateTime?, DateTime?) Function(ChildProfileRecord) consents,
  ) {
    final idx = _children.indexWhere((c) => c.id == childId);
    final c = _children[idx];
    final (audio, photo, transcript) = consents(c);
    return _children[idx] = ChildProfileRecord(
      id: c.id,
      participantCode: c.participantCode,
      ageYears: c.ageYears,
      gender: c.gender,
      grade: c.grade,
      ownerId: c.ownerId,
      createdAt: c.createdAt,
      audioConsentAt: audio,
      photoConsentAt: photo,
      transcriptConsentAt: transcript,
    );
  }

  @override
  Future<List<String>> deleteChildData(int childId) async {
    final ids = {
      for (final a in _assessments)
        if (a.childId == childId) a.id,
    };
    final paths = [
      for (final r in _recordings)
        if (ids.contains(r.assessmentId) && r.deletedAt == null) r.filePath,
    ];
    _activities.removeWhere((x) => ids.contains(x.assessmentId));
    _results.removeWhere((x) => ids.contains(x.assessmentId));
    _responses.removeWhere((x) => ids.contains(x.assessmentId));
    _recordings.removeWhere((x) => ids.contains(x.assessmentId));
    _photos.removeWhere((key, _) => ids.contains(key.$1));
    _assessments.removeWhere((x) => ids.contains(x.id));
    _adaptive.removeWhere((x) => x.childId == childId);
    _children.removeWhere((c) => c.id == childId);
    _invites.removeWhere((_, invite) => invite.childId == childId);
    _access.removeWhere((grant) => grant.$1 == childId);
    return paths;
  }

  @override
  Future<void> createInvite({
    required int childId,
    required String codeHash,
    required DateTime expiresAt,
  }) async {
    _invites[codeHash] = (childId: childId, expiresAt: expiresAt);
  }

  @override
  Future<int?> acceptInvite({
    required String codeHash,
    required int assessorId,
  }) async {
    final invite = _invites.remove(codeHash);
    if (invite == null || invite.expiresAt.isBefore(DateTime.now().toUtc())) {
      return null;
    }
    _access.add((invite.childId, assessorId));
    return invite.childId;
  }

  @override
  Future<List<UserRecord>> listAssessors(int childId) async => [
        for (final user in _users)
          if (_access.contains((childId, user.id))) user,
      ];

  @override
  Future<void> removeAssessor(int childId, int assessorId) async {
    _access.remove((childId, assessorId));
  }

  bool _canRead(_MutableAssessment a, int userId) => _children.any(
        (c) =>
            c.id == a.childId &&
            (c.ownerId == userId ||
                (a.userId == userId && _isAccessible(c, userId))),
      );

  bool _isAccessible(ChildProfileRecord child, int userId) =>
      child.ownerId == userId ||
      _access.contains((child.id, userId)) ||
      (child.ownerId == null &&
          demoParticipantCodes.contains(child.participantCode));

  @override
  Future<List<ChildProfileRecord>> listAccessibleChildren(int userId) async {
    final result = _children.where((c) => _isAccessible(c, userId)).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return result;
  }

  @override
  Future<ChildProfileRecord?> findAccessibleChild(
    int userId,
    int childId,
  ) async {
    for (final child in _children) {
      if (child.id == childId && _isAccessible(child, userId)) return child;
    }
    return null;
  }

  @override
  Future<ChildProfileRecord?> findChildById(int childId) async {
    for (final child in _children) {
      if (child.id == childId) return child;
    }
    return null;
  }

  AssessmentRecord _hydrate(_MutableAssessment a) {
    final activities = _activities
        .where((act) => act.assessmentId == a.id)
        .toList()
      ..sort((x, y) => x.id.compareTo(y.id));
    ScreeningResultRecord? result;
    for (final r in _results) {
      if (r.assessmentId == a.id) {
        result = r;
        break;
      }
    }
    return AssessmentRecord(
      id: a.id,
      childId: a.childId,
      userId: a.userId,
      assessmentType: a.assessmentType,
      status: a.status,
      ageGroup: a.ageGroup,
      session: a.session,
      createdAt: a.createdAt,
      updatedAt: a.updatedAt,
      completedAt: a.completedAt,
      inferenceStatus: a.inferenceStatus,
      inferenceError: a.inferenceError,
      featuresExtractedAt: a.featuresExtractedAt,
      activities: activities,
      result: result,
    );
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
    final open = _assessments
        .where(
          (a) =>
              a.userId == userId &&
              a.childId == childId &&
              a.assessmentType == assessmentType &&
              a.status == assessmentInProgress,
        )
        .toList()
      ..sort((a, b) => b.id.compareTo(a.id));

    if (open.isNotEmpty) {
      return (assessment: _hydrate(open.first), created: false);
    }

    final now = DateTime.now().toUtc();
    final created = _MutableAssessment(
      id: ++_assessmentSeq,
      childId: childId,
      userId: userId,
      assessmentType: assessmentType,
      status: assessmentInProgress,
      ageGroup: ageGroup,
      session: session,
      createdAt: now,
      updatedAt: now,
    );
    _assessments.add(created);
    return (assessment: _hydrate(created), created: true);
  }

  @override
  Future<List<AdaptiveTestRecord>> listAdaptiveTests(
    int userId, {
    int? childId,
  }) async =>
      [
        for (final t in _adaptive)
          if (childId == null || t.childId == childId)
            if (_children.any(
              (c) =>
                  c.id == t.childId &&
                  (c.ownerId == userId ||
                      (t.userId == userId && _isAccessible(c, userId))),
            ))
              t,
      ];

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
    final test = AdaptiveTestRecord(
      id: _adaptive.length + 1,
      childId: childId,
      userId: userId,
      skill: skill,
      startLevel: startLevel,
      endLevel: endLevel,
      answers: answers,
      training: training,
      createdAt: DateTime.now().toUtc(),
    );
    _adaptive.add(test);
    return test;
  }

  @override
  Future<List<AssessmentRecord>> listOwnedAssessments(
    int userId, {
    int? childId,
    String? status,
  }) async {
    final matching = _assessments.where((a) {
      if (!_canRead(a, userId)) return false;
      if (childId != null && a.childId != childId) return false;
      if (status != null && a.status != status) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return [for (final a in matching) _hydrate(a)];
  }

  @override
  Future<AssessmentRecord?> findOwnedAssessment(
    int userId,
    int assessmentId,
  ) async {
    for (final a in _assessments) {
      if (a.id == assessmentId &&
          a.userId == userId &&
          _children.any(
            (c) => c.id == a.childId && _isAccessible(c, userId),
          )) {
        return _hydrate(a);
      }
    }
    return null;
  }

  @override
  Future<AssessmentRecord?> findVisibleAssessment(
    int userId,
    int assessmentId,
  ) async {
    for (final a in _assessments) {
      if (a.id == assessmentId && _canRead(a, userId)) return _hydrate(a);
    }
    return null;
  }

  @override
  Future<AssessmentRecord> updateAssessmentStatus({
    required int assessmentId,
    required String status,
    bool setCompletedAt = false,
  }) async {
    final assessment = _assessments.firstWhere((a) => a.id == assessmentId);
    final now = DateTime.now().toUtc();
    assessment.status = status;
    assessment.updatedAt = now;
    if (setCompletedAt) {
      assessment.completedAt = now;
    }
    return _hydrate(assessment);
  }

  @override
  Future<void> setInferenceState({
    required int assessmentId,
    required String inferenceStatus,
    String? inferenceError,
  }) async {
    final assessment = _assessments.firstWhere((a) => a.id == assessmentId);
    assessment.inferenceStatus = inferenceStatus;
    assessment.inferenceError = inferenceError;
  }

  @override
  Future<ActivityStatusRecord> upsertActivityStatus({
    required int assessmentId,
    required String activityKey,
    required String status,
  }) async {
    final now = DateTime.now().toUtc();
    final idx = _activities.indexWhere(
      (a) => a.assessmentId == assessmentId && a.activityKey == activityKey,
    );
    final ActivityStatusRecord saved;
    if (idx == -1) {
      saved = ActivityStatusRecord(
        id: ++_activitySeq,
        assessmentId: assessmentId,
        activityKey: activityKey,
        status: status,
        createdAt: now,
        updatedAt: now,
      );
      _activities.add(saved);
    } else {
      final existing = _activities[idx];
      saved = ActivityStatusRecord(
        id: existing.id,
        assessmentId: existing.assessmentId,
        activityKey: existing.activityKey,
        status: status,
        createdAt: existing.createdAt,
        updatedAt: now,
      );
      _activities[idx] = saved;
    }
    final assessment = _assessments.firstWhere((a) => a.id == assessmentId);
    assessment.updatedAt = now;
    return saved;
  }

  @override
  Future<List<ActivityStatusRecord>> listActivityStatuses(
    int assessmentId,
  ) async {
    return _activities.where((a) => a.assessmentId == assessmentId).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  /// Saving data for a module moves it from not started to in progress.
  void _markActivityStarted(int assessmentId, String activityKey) {
    final now = DateTime.now().toUtc();
    final idx = _activities.indexWhere(
      (a) => a.assessmentId == assessmentId && a.activityKey == activityKey,
    );
    if (idx == -1) {
      _activities.add(
        ActivityStatusRecord(
          id: ++_activitySeq,
          assessmentId: assessmentId,
          activityKey: activityKey,
          status: activityInProgress,
          createdAt: now,
          updatedAt: now,
        ),
      );
      return;
    }
    final existing = _activities[idx];
    if (existing.status != activityNotStarted) return;
    _activities[idx] = ActivityStatusRecord(
      id: existing.id,
      assessmentId: assessmentId,
      activityKey: activityKey,
      status: activityInProgress,
      createdAt: existing.createdAt,
      updatedAt: now,
    );
  }

  @override
  Future<List<ItemResponseRecord>> listResponses(int assessmentId) async {
    return _responses.where((r) => r.assessmentId == assessmentId).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  @override
  Future<ItemResponseRecord> saveResponse({
    required int assessmentId,
    required String itemId,
    required ItemResponseValues values,
  }) async {
    _markActivityStarted(assessmentId, values.activityKey);
    final now = DateTime.now().toUtc();
    final idx = _responses.indexWhere(
      (r) => r.assessmentId == assessmentId && r.itemId == itemId,
    );
    final existing = idx == -1 ? null : _responses[idx];
    final saved = ItemResponseRecord(
      id: existing?.id ?? ++_responseSeq,
      assessmentId: assessmentId,
      activityKey: existing?.activityKey ?? values.activityKey,
      itemId: itemId,
      response: values.response,
      mark: values.mark,
      remarks: values.remarks,
      durationMs: values.durationMs,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    if (idx == -1) {
      _responses.add(saved);
    } else {
      _responses[idx] = saved;
    }
    return saved;
  }

  @override
  Future<List<HandwritingPhotoRecord>> listPhotos(int assessmentId) async => [
        for (final (photo, _) in _photos.values)
          if (photo.assessmentId == assessmentId) photo,
      ];

  @override
  Future<Uint8List?> findPhoto(int assessmentId, String itemId) async =>
      _photos[(assessmentId, itemId)]?.$2;

  @override
  Future<HandwritingPhotoRecord> savePhoto({
    required int assessmentId,
    required String itemId,
    required Uint8List jpeg,
  }) async {
    _markActivityStarted(assessmentId, 'handwriting');
    final saved = HandwritingPhotoRecord(
      assessmentId: assessmentId,
      itemId: itemId,
      sizeBytes: jpeg.length,
      updatedAt: DateTime.now().toUtc(),
    );
    _photos[(assessmentId, itemId)] = (saved, jpeg);
    return saved;
  }

  @override
  Future<void> deletePhoto(int assessmentId, String itemId) async {
    _photos.remove((assessmentId, itemId));
  }

  @override
  Future<List<AudioRecordingRecord>> listRecordings(int assessmentId) async {
    return _recordings.where((r) => r.assessmentId == assessmentId).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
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
    _markActivityStarted(assessmentId, activityKey);
    final now = DateTime.now().toUtc();
    final idx = _recordings.indexWhere(
      (r) => r.assessmentId == assessmentId && r.activityKey == activityKey,
    );
    final existing = idx == -1 ? null : _recordings[idx];
    final saved = AudioRecordingRecord(
      id: existing?.id ?? ++_recordingSeq,
      assessmentId: assessmentId,
      activityKey: activityKey,
      filePath: filePath,
      sizeBytes: sizeBytes,
      durationMs: durationMs,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    if (idx == -1) {
      _recordings.add(saved);
    } else {
      _recordings[idx] = saved;
    }
    final previous = existing?.filePath;
    return (
      recording: saved,
      replacedPath: previous != null && previous != filePath ? previous : null,
    );
  }

  @override
  Future<List<int>> markFeaturesExtracted(List<int> assessmentIds) async {
    final marked = <int>[];
    for (final a in _assessments) {
      if (assessmentIds.contains(a.id) &&
          a.status == assessmentCompleted &&
          a.featuresExtractedAt == null) {
        a.featuresExtractedAt = DateTime.now().toUtc();
        marked.add(a.id);
      }
    }
    return marked..sort();
  }

  @override
  Future<List<AudioRecordingRecord>> listPurgeableRecordings() async {
    final extracted = {
      for (final a in _assessments)
        if (a.featuresExtractedAt != null) a.id,
    };
    return _recordings
        .where((r) => r.deletedAt == null && extracted.contains(r.assessmentId))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  @override
  Future<void> markRecordingDeleted(int recordingId) async {
    final idx = _recordings.indexWhere((r) => r.id == recordingId);
    final r = _recordings[idx];
    _recordings[idx] = AudioRecordingRecord(
      id: r.id,
      assessmentId: r.assessmentId,
      activityKey: r.activityKey,
      filePath: r.filePath,
      sizeBytes: r.sizeBytes,
      durationMs: r.durationMs,
      deletedAt: DateTime.now().toUtc(),
      transcript: r.transcript,
      createdAt: r.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<AudioRecordingRecord?> saveTranscript(
    AudioRecordingRecord recording,
    List<HeardWord> words,
  ) async {
    final idx = _recordings.indexWhere((r) =>
        r.id == recording.id &&
        r.updatedAt == recording.updatedAt &&
        r.deletedAt == null);
    if (idx == -1) return null;
    final r = _recordings[idx];
    return _recordings[idx] = AudioRecordingRecord(
      id: r.id,
      assessmentId: r.assessmentId,
      activityKey: r.activityKey,
      filePath: r.filePath,
      sizeBytes: r.sizeBytes,
      durationMs: r.durationMs,
      transcript: words,
      createdAt: r.createdAt,
      updatedAt: r.updatedAt,
    );
  }

  /// Test hook: points a saved recording at another path, as an older
  /// release would have stored it.
  void setRecordingPathForTest(
    int assessmentId,
    String activityKey,
    String filePath,
  ) {
    final idx = _recordings.indexWhere(
      (r) => r.assessmentId == assessmentId && r.activityKey == activityKey,
    );
    final r = _recordings[idx];
    _recordings[idx] = AudioRecordingRecord(
      id: r.id,
      assessmentId: r.assessmentId,
      activityKey: r.activityKey,
      filePath: filePath,
      sizeBytes: r.sizeBytes,
      durationMs: r.durationMs,
      createdAt: r.createdAt,
      updatedAt: r.updatedAt,
    );
  }

  @override
  Future<ScreeningResultRecord> saveResultAndCompleteInference({
    required int assessmentId,
    required ScreeningModelOutput output,
  }) async {
    if (_results.any((r) => r.assessmentId == assessmentId)) {
      throw const DuplicateRecordException(
        'A result already exists for this assessment',
      );
    }
    final record = ScreeningResultRecord(
      id: ++_resultSeq,
      assessmentId: assessmentId,
      modelVersion: output.modelVersion,
      resultCategory: output.resultCategory,
      confidenceScore: output.confidenceScore,
      modalityScores: output.modalityScores == null
          ? null
          : Map<String, double>.unmodifiable(output.modalityScores!),
      createdAt: DateTime.now().toUtc(),
    );
    _results.add(record);
    final assessment = _assessments.firstWhere((a) => a.id == assessmentId);
    assessment.inferenceStatus = inferenceCompleted;
    assessment.inferenceError = null;
    return record;
  }

  @override
  Future<List<ScreeningResultRecord>> listOwnedResults(int userId) async {
    final ownedIds = {
      for (final a in _assessments)
        if (_canRead(a, userId)) a.id,
    };
    return _results.where((r) => ownedIds.contains(r.assessmentId)).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  @override
  Future<ScreeningResultRecord?> findOwnedResult(
    int userId,
    int resultId,
  ) async {
    final ownedIds = {
      for (final a in _assessments)
        if (_canRead(a, userId)) a.id,
    };
    for (final r in _results) {
      if (r.id == resultId && ownedIds.contains(r.assessmentId)) return r;
    }
    return null;
  }
}

class _MutableAssessment {
  final int id;
  final int childId;
  final int? userId;
  final String assessmentType;
  String status;
  final String? ageGroup;
  final String? session;
  final DateTime createdAt;
  DateTime? updatedAt;
  DateTime? completedAt;
  String? inferenceStatus;
  String? inferenceError;
  DateTime? featuresExtractedAt;

  _MutableAssessment({
    required this.id,
    required this.childId,
    this.userId,
    required this.assessmentType,
    required this.status,
    this.ageGroup,
    this.session,
    required this.createdAt,
    this.updatedAt,
  });
}
