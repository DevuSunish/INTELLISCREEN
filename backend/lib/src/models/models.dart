import '../core/constants.dart';
import '../core/google_auth.dart' show googleAccountHash;
import '../core/speech_to_text.dart';

String? toUtcIso(DateTime? value) => value?.toUtc().toIso8601String();

class UserRecord {
  final int id;
  final String email;
  final String passwordHash;
  final String role;

  /// Added with the Create Account page; null for accounts created before it.
  final String? fullName;
  final String? phone;
  final DateTime createdAt;

  /// A password account now opened by Google sign-in instead of its password.
  final bool googleLinked;

  const UserRecord({
    required this.id,
    required this.email,
    required this.passwordHash,
    required this.role,
    this.fullName,
    this.phone,
    required this.createdAt,
    this.googleLinked = false,
  });

  Map<String, dynamic> toResponseJson() => {
        'id': id,
        'email': email,
        'role': role,
        'full_name': fullName,
        'phone': phone,
        // Such an account has no password to change.
        'uses_google': googleLinked || passwordHash == googleAccountHash,
      };
}

class ChildProfileRecord {
  final int id;
  final String participantCode;
  final int? ageYears;
  final String? gender;
  final String? grade;
  final int? ownerId;
  final DateTime createdAt;

  /// When the parent/guardian consented to audio recording; null if not yet.
  final DateTime? audioConsentAt;

  /// When the parent/guardian consented to handwriting photos; null if not yet.
  final DateTime? photoConsentAt;

  /// When the parent/guardian consented to the reading recording being sent to
  /// Deepgram and turned into words; null if not yet.
  final DateTime? transcriptConsentAt;

  const ChildProfileRecord({
    required this.id,
    required this.participantCode,
    this.ageYears,
    this.gender,
    this.grade,
    this.ownerId,
    required this.createdAt,
    this.audioConsentAt,
    this.photoConsentAt,
    this.transcriptConsentAt,
  });

  bool get isDemo =>
      ownerId == null && demoParticipantCodes.contains(participantCode);

  /// Demo profiles never need consent.
  bool get allowsPhotos => isDemo || photoConsentAt != null;
  bool get allowsTranscripts => isDemo || transcriptConsentAt != null;

  /// [viewerId] is the account asking: the app shows owner actions only when
  /// `is_owner` is true.
  Map<String, dynamic> toResponseJson({int? viewerId}) => {
        'id': id,
        'is_owner': viewerId != null && ownerId == viewerId,
        'participant_code': participantCode,
        'age_years': ageYears,
        'gender': gender,
        'grade': grade,
        'is_demo': isDemo,
        'audio_consent_at':
            audioConsentAt == null ? null : toUtcIso(audioConsentAt!),
        'photo_consent_at':
            photoConsentAt == null ? null : toUtcIso(photoConsentAt!),
        'transcript_consent_at': toUtcIso(transcriptConsentAt),
        'created_at': toUtcIso(createdAt),
      };
}

class ActivityStatusRecord {
  final int id;
  final int assessmentId;
  final String activityKey;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ActivityStatusRecord({
    required this.id,
    required this.assessmentId,
    required this.activityKey,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toResponseJson() => {
        'id': id,
        'assessment_id': assessmentId,
        'activity_key': activityKey,
        'status': status,
        'created_at': toUtcIso(createdAt),
        'updated_at': toUtcIso(updatedAt),
      };
}

class ScreeningResultRecord {
  final int id;
  final int assessmentId;
  final String? modelVersion;
  final String? resultCategory;
  final double? confidenceScore;
  final Map<String, double>? modalityScores;
  final DateTime createdAt;

  const ScreeningResultRecord({
    required this.id,
    required this.assessmentId,
    this.modelVersion,
    this.resultCategory,
    this.confidenceScore,
    this.modalityScores,
    required this.createdAt,
  });

  Map<String, dynamic> toResponseJson() => {
        'id': id,
        'assessment_id': assessmentId,
        'model_version': modelVersion,
        'result_category': resultCategory,
        'confidence_score': confidenceScore,
        'modality_scores': modalityScores,
        'created_at': toUtcIso(createdAt),
      };
}

class AssessmentRecord {
  final int id;
  final int childId;
  final int? userId;
  final String assessmentType;
  final String status;

  /// Chosen by the assessor when starting; selects the protocol content.
  /// Null for assessments started before age groups existed.
  final String? ageGroup;
  final String? session;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? completedAt;
  final String? inferenceStatus;
  final String? inferenceError;

  /// When the audio features of this assessment were extracted; after that
  /// its recordings may be deleted.
  final DateTime? featuresExtractedAt;
  final List<ActivityStatusRecord> activities;
  final ScreeningResultRecord? result;

  const AssessmentRecord({
    required this.id,
    required this.childId,
    this.userId,
    required this.assessmentType,
    required this.status,
    this.ageGroup,
    this.session,
    required this.createdAt,
    this.updatedAt,
    this.completedAt,
    this.inferenceStatus,
    this.inferenceError,
    this.featuresExtractedAt,
    this.activities = const [],
    this.result,
  });

  bool get hasResult => result != null;

  Map<String, dynamic> toResponseJson() => {
        'id': id,
        'child_id': childId,
        'assessment_type': assessmentType,
        'status': status,
        'age_group': ageGroup,
        'session': session,
        'created_at': toUtcIso(createdAt),
        'updated_at': toUtcIso(updatedAt),
        'completed_at': toUtcIso(completedAt),
        'activities': [for (final a in activities) a.toResponseJson()],
        'inference_status': inferenceStatus,
        'inference_error': inferenceError,
        'features_extracted_at': toUtcIso(featuresExtractedAt),
        'has_result': hasResult,
      };

  Map<String, dynamic> toHistoryItemJson() => {
        'assessment_id': id,
        'assessment_type': assessmentType,
        'assessment_status': status,
        'age_group': ageGroup,
        'session': session,
        'assessment_date': toUtcIso(createdAt),
        'updated_at': toUtcIso(updatedAt),
        'completed_at': toUtcIso(completedAt),
        'activities': [for (final a in activities) a.toResponseJson()],
        'inference_status': inferenceStatus,
        'inference_error': inferenceError,
        'result': result?.toResponseJson(),
      };
}

/// What was recorded for one protocol item of an assessment.
///
/// Phonological items carry a mark (and, for multiple choice, the chosen
/// option); timed items (handwriting copy/dictation, RAN grid) carry a duration.
class ItemResponseRecord {
  final int id;
  final int assessmentId;
  final String activityKey;
  final String itemId;

  /// Multiple choice: the text of the chosen option.
  final String? response;
  final String? mark;
  final String? remarks;
  final int? durationMs;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ItemResponseRecord({
    required this.id,
    required this.assessmentId,
    required this.activityKey,
    required this.itemId,
    this.response,
    this.mark,
    this.remarks,
    this.durationMs,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toResponseJson() => {
        'id': id,
        'assessment_id': assessmentId,
        'activity_key': activityKey,
        'item_id': itemId,
        'response': response,
        'mark': mark,
        'remarks': remarks,
        'duration_ms': durationMs,
        'updated_at': toUtcIso(updatedAt),
      };
}

/// The values saved for one item; see [ItemResponseRecord].
class ItemResponseValues {
  final String activityKey;
  final String? response;
  final String? mark;
  final String? remarks;
  final int? durationMs;

  const ItemResponseValues({
    required this.activityKey,
    this.response,
    this.mark,
    this.remarks,
    this.durationMs,
  });
}

List<Map<String, Object>>? transcriptToJson(List<HeardWord>? words) =>
    words == null
        ? null
        : [
            for (final w in words) {'word': w.word, 'confidence': w.confidence},
          ];

/// A WAV recording of one activity; the file lives under the recordings
/// directory. Re-recording replaces both the file and this row.
/// A photo of one handwriting task's sheet. The picture itself stays in the
/// database and is read separately.
class HandwritingPhotoRecord {
  final int assessmentId;
  final String itemId;
  final int sizeBytes;
  final DateTime updatedAt;

  const HandwritingPhotoRecord({
    required this.assessmentId,
    required this.itemId,
    required this.sizeBytes,
    required this.updatedAt,
  });

  Map<String, dynamic> toResponseJson() => {
        'assessment_id': assessmentId,
        'item_id': itemId,
        'size_bytes': sizeBytes,
        'updated_at': toUtcIso(updatedAt),
      };
}

class AudioRecordingRecord {
  final int id;
  final int assessmentId;
  final String activityKey;

  /// Relative to the recordings directory, with `/` separators.
  final String filePath;
  final String contentType;
  final int sizeBytes;
  final int? durationMs;

  /// Set when the WAV file was deleted after feature extraction; the row is
  /// kept as a record that the recording existed.
  final DateTime? deletedAt;

  /// The words heard in it; null until they were asked for.
  final List<HeardWord>? transcript;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AudioRecordingRecord({
    required this.id,
    required this.assessmentId,
    required this.activityKey,
    required this.filePath,
    this.contentType = 'audio/wav',
    required this.sizeBytes,
    this.durationMs,
    this.deletedAt,
    this.transcript,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toResponseJson() => {
        'id': id,
        'assessment_id': assessmentId,
        'activity_key': activityKey,
        'file_path': filePath,
        'deleted_at': toUtcIso(deletedAt),
        'size_bytes': sizeBytes,
        'duration_ms': durationMs,
        'transcript': transcriptToJson(transcript),
        'updated_at': toUtcIso(updatedAt),
      };
}

/// One question of an adaptive test and whether it was answered right.
typedef AdaptiveAnswer = ({int level, String ask, bool correct});

/// A finished adaptive test. Levels are steps of difficulty, not a result.
class AdaptiveTestRecord {
  final int id;
  final int childId;
  final int userId;
  final String skill;
  final int startLevel;
  final int endLevel;
  final List<AdaptiveAnswer> answers;

  /// Practice with help: it does not change the level or close a test. The
  /// answers are the first try of each question.
  final bool training;
  final DateTime createdAt;

  const AdaptiveTestRecord({
    required this.id,
    required this.childId,
    required this.userId,
    required this.skill,
    required this.startLevel,
    required this.endLevel,
    required this.answers,
    this.training = false,
    required this.createdAt,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'skill': skill,
        'start_level': startLevel,
        'end_level': endLevel,
        'correct': answers.where((a) => a.correct).length,
        'questions': answers.length,
        'created_at': toUtcIso(createdAt),
      };
}
