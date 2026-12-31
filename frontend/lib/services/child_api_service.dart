import 'dart:convert';
import 'dart:typed_data';

import '../models/adaptive.dart';
import '../models/assessment_activity.dart';
import '../models/assessment_content.dart';
import '../models/json_utils.dart';
import '../models/progress.dart';
import 'api_client.dart';

/// An assessor the parent gave access to a child.
class Assessor {
  const Assessor({required this.id, required this.email, this.name});

  final int id;
  final String email;
  final String? name;

  factory Assessor.fromJson(Map<String, dynamic> json) => Assessor(
    id: readInt(json, 'id'),
    email: readString(json, 'email'),
    name: readOptionalString(json, 'full_name'),
  );
}

/// The invitation code in whatever was pasted: the link, or the code alone.
String? inviteCodeFrom(String text) =>
    RegExp(r'(?<![A-Za-z0-9_-])[A-Za-z0-9_-]{24}(?![A-Za-z0-9_-])')
        .firstMatch(text)
        ?.group(0);

/// Child profiles, assessments, activity statuses and progress.
class ChildApiService {
  ChildApiService({this._client});

  final ApiClient? _client;
  ApiClient get client => _client ?? ApiClient.shared;

  Future<List<BackendChild>> getChildren() async {
    final data = await client.get('/children/');
    return client.parse(
      () =>
          asJsonList(data)
              .map((item) => BackendChild.fromJson(asJsonMap(item)))
              .toList(),
    );
  }

  /// The account's in-progress assessment for this child, if there is one.
  Future<AssessmentSummary?> findActiveAssessment(int childId) async {
    final data = await client.get(
      '/assessments/',
      query: {
        'child_id': '$childId',
        'status': AssessmentStatus.inProgress.apiValue,
      },
    );
    final assessments = client.parse(
      () => asJsonList(data)
          .map((item) => AssessmentSummary.fromAssessmentJson(asJsonMap(item)))
          .toList(),
    );
    return assessments.isEmpty ? null : assessments.last;
  }

  /// Creates a profile owned by the signed-in account.
  Future<BackendChild> createChild({
    String? participantCode,
    required int ageYears,
    String? gender,
    String? grade,
    bool audioConsent = false,
    bool photoConsent = false,
    bool transcriptConsent = false,
  }) async {
    final data = await client.post('/children/', {
      'participant_code': ?participantCode,
      'age_years': ageYears,
      'gender': gender,
      'grade': grade,
      'audio_consent': audioConsent,
      'photo_consent': photoConsent,
      'transcript_consent': transcriptConsent,
    });
    return client.parse(() => BackendChild.fromJson(asJsonMap(data)));
  }

  /// A one-time link that gives an assessor access to this child.
  Future<String> createInvite(int childId) async {
    final data = await client.post('/children/$childId/invites', const {});
    return client.parse(() => readString(asJsonMap(data), 'link'));
  }

  Future<BackendChild> acceptInvite(String code) async {
    final data = await client.post('/invites/accept', {'code': code});
    return client.parse(() => BackendChild.fromJson(asJsonMap(data)));
  }

  Future<List<Assessor>> getAssessors(int childId) async {
    final data = await client.get('/children/$childId/assessors');
    return client.parse(
      () =>
          asJsonList(data)
              .map((item) => Assessor.fromJson(asJsonMap(item)))
              .toList(),
    );
  }

  Future<void> removeAssessor(int childId, int assessorId) =>
      client.delete('/children/$childId/assessors/$assessorId');

  /// An assessor takes the child off their own list.
  Future<void> leaveChild(int childId) =>
      client.delete('/children/$childId/assessors/me');

  /// Records or withdraws the guardian's consent to audio recording, to
  /// handwriting photos and to speech to text. One left out stays as it is.
  Future<BackendChild> setConsent(
    int childId, {
    bool? audio,
    bool? photo,
    bool? transcript,
  }) async {
    final data = await client.put('/children/$childId/consent', {
      'consent': ?audio,
      'photo_consent': ?photo,
      'transcript_consent': ?transcript,
    });
    return client.parse(() => BackendChild.fromJson(asJsonMap(data)));
  }

  /// Withdrawal: deletes the child, their assessments and recordings.
  Future<void> deleteChild(int childId) => client.delete('/children/$childId');

  /// Starts an assessment for the chosen age group and session; the backend
  /// returns the open one if it already exists.
  Future<AssessmentSummary> startAssessment(
    int childId,
    String ageGroup, {
    String session = 'S01',
  }) async {
    final data = await client.post('/assessments/', {
      'child_id': childId,
      'assessment_type': 'screening',
      'age_group': ageGroup,
      'session': session,
    });
    return client.parse(
      () => AssessmentSummary.fromAssessmentJson(asJsonMap(data)),
    );
  }

  Future<AssessmentContent> getContent(int assessmentId) async {
    final data = await client.get('/assessments/$assessmentId/content');
    return client.parse(() => AssessmentContent.fromJson(asJsonMap(data)));
  }

  Future<List<SavedResponse>> getResponses(int assessmentId) async {
    final data = await client.get('/assessments/$assessmentId/responses');
    return client.parse(
      () =>
          asJsonList(data)
              .map((item) => SavedResponse.fromJson(asJsonMap(item)))
              .toList(),
    );
  }

  /// Saves one item: a chosen option, a mark, or a duration, plus remarks.
  Future<SavedResponse> saveResponse({
    required int assessmentId,
    required String itemId,
    String? response,
    ItemMark? mark,
    String? remarks,
    int? durationMs,
  }) async {
    final data = await client.put(
      '/assessments/$assessmentId/responses/${Uri.encodeComponent(itemId)}',
      {
        'response': ?response,
        'mark': ?mark?.apiValue,
        'remarks': ?remarks,
        'duration_ms': ?durationMs,
      },
    );
    return client.parse(() => SavedResponse.fromJson(asJsonMap(data)));
  }

  Future<List<SavedRecording>> getRecordings(int assessmentId) async {
    final data = await client.get('/assessments/$assessmentId/recordings');
    return client.parse(
      () =>
          asJsonList(data)
              .map((item) => SavedRecording.fromJson(asJsonMap(item)))
              .toList(),
    );
  }

  /// Uploads a WAV file; it replaces any earlier recording of the activity.
  Future<SavedRecording> uploadRecording({
    required int assessmentId,
    required String activityKey,
    required String filePath,
  }) async {
    final data = await client.putFile(
      '/assessments/$assessmentId/recordings/${Uri.encodeComponent(activityKey)}',
      filePath,
    );
    return client.parse(() => SavedRecording.fromJson(asJsonMap(data)));
  }

  /// Turns the reading recording into words, or returns those already saved.
  Future<SavedRecording> transcribeReading(int assessmentId) async {
    final data = await client.post(
      '/assessments/$assessmentId/recordings/reading/words',
      const <String, Object>{},
    );
    return client.parse(() => SavedRecording.fromJson(asJsonMap(data)));
  }

  String _photoPath(int assessmentId, String itemId) =>
      '/assessments/$assessmentId/photos/${Uri.encodeComponent(itemId)}';

  Future<List<SavedPhoto>> getPhotos(int assessmentId) async {
    final data = await client.get('/assessments/$assessmentId/photos');
    return client.parse(
      () =>
          asJsonList(data)
              .map((item) => SavedPhoto.fromJson(asJsonMap(item)))
              .toList(),
    );
  }

  /// The JPEG of one handwriting photo.
  Future<Uint8List> getPhoto(int assessmentId, String itemId) async {
    final data = await client.get(_photoPath(assessmentId, itemId));
    return client.parse(
      () => base64Decode(readString(asJsonMap(data), 'jpeg_base64')),
    );
  }

  /// Uploads a photo; it replaces any earlier one of the task.
  Future<SavedPhoto> uploadPhoto({
    required int assessmentId,
    required String itemId,
    required String filePath,
  }) async {
    final data = await client.putFile(
      _photoPath(assessmentId, itemId),
      filePath,
      contentType: 'image/jpeg',
    );
    return client.parse(() => SavedPhoto.fromJson(asJsonMap(data)));
  }

  Future<void> deletePhoto(int assessmentId, String itemId) =>
      client.delete(_photoPath(assessmentId, itemId));

  Future<ActivityStatus> setActivityStatus({
    required int assessmentId,
    required String activityKey,
    required ActivityStatus status,
  }) async {
    final data = await client.put(
      '/assessments/$assessmentId/activities/${Uri.encodeComponent(activityKey)}',
      {'status': status.apiValue},
    );
    return client.parse(
      () => ActivityStatusApi.fromApi(readString(asJsonMap(data), 'status')),
    );
  }

  Future<AssessmentSummary> updateAssessmentStatus({
    required int assessmentId,
    required AssessmentStatus status,
  }) async {
    final data = await client.patch('/assessments/$assessmentId/status', {
      'status': status.apiValue,
    });
    return client.parse(
      () => AssessmentSummary.fromAssessmentJson(asJsonMap(data)),
    );
  }

  Future<ChildProgress> getProgress(int childId) async {
    final data = await client.get('/progress/$childId');
    return client.parse(() => ChildProgress.fromJson(asJsonMap(data)));
  }

  /// The new and finished adaptive tests of all children.
  Future<List<AdaptiveChild>> getAdaptive() async {
    final data = await client.get('/adaptive');
    return client.parse(
      () => [
        for (final item in asJsonList(data))
          AdaptiveChild.fromJson(asJsonMap(item)),
      ],
    );
  }

  /// The questions of a new test, or those to train with.
  Future<AdaptiveTest> getAdaptiveTest(
    int childId,
    AdaptiveSkill skill, {
    bool training = false,
  }) async {
    final data = await client.get(
      '/adaptive/$childId/${skill.name}${training ? '?training=1' : ''}',
    );
    return client.parse(() => AdaptiveTest.fromJson(asJsonMap(data)));
  }

  Future<AdaptiveResult> saveAdaptiveTest(int childId, AdaptiveRun run) async {
    final training = run is TrainingRun;
    final path = '/adaptive/$childId${training ? '/training' : ''}';
    final data = await client.post(path, {
      'skill': run.test.skill.name,
      if (!training) 'start_level': run.test.level,
      'answers': [
        for (final a in run.answers)
          {'level': a.level, 'ask': a.ask, 'correct': a.correct},
      ],
    });
    return client.parse(() => AdaptiveResult.fromJson(asJsonMap(data)));
  }
}
