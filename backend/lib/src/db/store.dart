import 'dart:typed_data';

import '../core/speech_to_text.dart';
import '../models/models.dart';
import '../screening/adapter.dart';

class DuplicateRecordException implements Exception {
  final String message;
  const DuplicateRecordException(this.message);

  @override
  String toString() => 'DuplicateRecordException: $message';
}

/// Persistence contract implemented by Neon PostgreSQL and the test store.
abstract interface class DatabaseStore {
  Future<void> initDb();
  Future<void> close();

  Future<UserRecord> createUser({
    required String email,
    required String passwordHash,
    required String role,
    String? fullName,
    String? phone,
  });

  Future<UserRecord?> findUserByEmail(String email);

  /// Moves this password account over to Google sign-in.
  Future<void> linkGoogle(int userId);
  Future<UserRecord?> findUserById(int userId);

  Future<UserRecord> updateUser(
    int userId, {
    required String fullName,
    required String? phone,
  });
  Future<void> setPasswordHash(int userId, String passwordHash);

  Future<ChildProfileRecord> createChild({
    required String participantCode,
    int? ageYears,
    String? gender,
    String? grade,
    required int ownerId,
    DateTime? audioConsentAt,
    DateTime? photoConsentAt,
    DateTime? transcriptConsentAt,
  });

  /// Records (or, with null, withdraws) the guardian's consent to audio
  /// recording. Returns the updated child.
  Future<ChildProfileRecord> setAudioConsent(
    int childId,
    DateTime? audioConsentAt,
  );

  /// The same for photos of the child's handwriting.
  Future<ChildProfileRecord> setPhotoConsent(
    int childId,
    DateTime? photoConsentAt,
  );

  /// The same for turning the reading recording into words with Deepgram.
  Future<ChildProfileRecord> setTranscriptConsent(
    int childId,
    DateTime? transcriptConsentAt,
  );

  /// Deletes a child and everything recorded about them (assessments,
  /// answers, results, recording rows). Returns the recording file paths so
  /// the caller can delete the files.
  Future<List<String>> deleteChildData(int childId);

  /// Saves a one-time invitation to a child. Only the hash of its code is kept.
  Future<void> createInvite({
    required int childId,
    required String codeHash,
    required DateTime expiresAt,
  });

  /// Uses up an unexpired, unused invitation and gives [assessorId] access to
  /// its child. Returns the child id, or null if the invitation is not usable.
  Future<int?> acceptInvite({
    required String codeHash,
    required int assessorId,
  });

  /// The assessors who were given access to this child.
  Future<List<UserRecord>> listAssessors(int childId);
  Future<void> removeAssessor(int childId, int assessorId);

  /// Children the account owns or was invited to.
  Future<List<ChildProfileRecord>> listAccessibleChildren(int userId);
  Future<ChildProfileRecord?> findAccessibleChild(int userId, int childId);
  Future<ChildProfileRecord?> findChildById(int childId);

  /// Returns the account's newest in-progress assessment of this child and
  /// type, whatever its age group, or creates one with [ageGroup] and [session].
  Future<({AssessmentRecord assessment, bool created})>
      startOrResumeAssessment({
    required int userId,
    required int childId,
    required String assessmentType,
    required String ageGroup,
    required String session,
  });

  /// Assessments the account may read: those of its own children, and those
  /// it ran for a child it can still access.
  Future<List<AssessmentRecord>> listOwnedAssessments(
    int userId, {
    int? childId,
    String? status,
  });

  /// An assessment the account ran and may still change.
  Future<AssessmentRecord?> findOwnedAssessment(int userId, int assessmentId);

  /// An assessment the account may read (see [listOwnedAssessments]).
  Future<AssessmentRecord?> findVisibleAssessment(int userId, int assessmentId);

  Future<AssessmentRecord> updateAssessmentStatus({
    required int assessmentId,
    required String status,
    bool setCompletedAt = false,
  });

  Future<void> setInferenceState({
    required int assessmentId,
    required String inferenceStatus,
    String? inferenceError,
  });

  Future<ActivityStatusRecord> upsertActivityStatus({
    required int assessmentId,
    required String activityKey,
    required String status,
  });

  Future<List<ActivityStatusRecord>> listActivityStatuses(int assessmentId);

  Future<List<ItemResponseRecord>> listResponses(int assessmentId);

  /// Creates or replaces the response to one item (idempotent) and moves its
  /// activity from not started to in progress, in one transaction.
  Future<ItemResponseRecord> saveResponse({
    required int assessmentId,
    required String itemId,
    required ItemResponseValues values,
  });

  Future<List<AudioRecordingRecord>> listRecordings(int assessmentId);

  /// Saves the words heard in [recording]. Returns null, saving nothing, if it
  /// was recorded again or deleted in the meantime. A new recording clears them.
  Future<AudioRecordingRecord?> saveTranscript(
    AudioRecordingRecord recording,
    List<HeardWord> words,
  );

  /// The handwriting photos of an assessment, without the pictures.
  Future<List<HandwritingPhotoRecord>> listPhotos(int assessmentId);

  /// The JPEG of one handwriting photo, or null if there is none.
  Future<Uint8List?> findPhoto(int assessmentId, String itemId);

  /// Creates or replaces the photo of one handwriting task and moves the
  /// activity from not started to in progress, in one transaction.
  Future<HandwritingPhotoRecord> savePhoto({
    required int assessmentId,
    required String itemId,
    required Uint8List jpeg,
  });

  Future<void> deletePhoto(int assessmentId, String itemId);

  /// Marks completed assessments as having had their features extracted.
  /// Returns the ids that were marked now: ids that are unknown, not completed
  /// or already marked are left out.
  Future<List<int>> markFeaturesExtracted(List<int> assessmentIds);

  /// Recordings not yet deleted whose assessment's features were extracted.
  Future<List<AudioRecordingRecord>> listPurgeableRecordings();

  /// Records that a recording's WAV file was deleted.
  Future<void> markRecordingDeleted(int recordingId);

  /// Creates or replaces the recording row of one activity and moves the
  /// activity from not started to in progress, in one transaction.
  /// Also returns the file path the row had before, if it was different.
  Future<({AudioRecordingRecord recording, String? replacedPath})>
      saveRecording({
    required int assessmentId,
    required String activityKey,
    required String filePath,
    required int sizeBytes,
    required int durationMs,
  });

  Future<ScreeningResultRecord> saveResultAndCompleteInference({
    required int assessmentId,
    required ScreeningModelOutput output,
  });

  Future<List<ScreeningResultRecord>> listOwnedResults(int userId);

  /// Finished adaptive tests and trainings, oldest first. The same rule as for assessments:
  /// a parent sees all of their children's, an assessor the ones they ran.
  Future<List<AdaptiveTestRecord>> listAdaptiveTests(int userId, {int? childId});

  Future<AdaptiveTestRecord> saveAdaptiveTest({
    required int childId,
    required int userId,
    required String skill,
    required int startLevel,
    required int endLevel,
    required List<AdaptiveAnswer> answers,
    bool training = false,
  });
  Future<ScreeningResultRecord?> findOwnedResult(int userId, int resultId);
}
