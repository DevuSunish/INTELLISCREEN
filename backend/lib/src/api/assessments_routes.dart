import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/config.dart';
import '../core/constants.dart';
import '../core/content.dart';
import '../core/errors.dart';
import '../core/security.dart';
import '../core/speech_to_text.dart';
import '../db/store.dart';
import '../models/models.dart';
import '../screening/adapter.dart';
import '../screening/service.dart';
import '../storage/recording_storage.dart';
import 'middleware.dart';
import 'photos.dart';
import 'recordings.dart';
import 'validation.dart';

typedef ScreeningAdapterProvider = ScreeningModelAdapter? Function();

void registerAssessmentRoutes(
  Router router,
  String prefix,
  DatabaseStore db,
  SecurityService security,
  ScreeningAdapterProvider adapterProvider,
  RecordingStorage storage,
  Transcriber? transcribe,
) {
  Future<AssessmentRecord> ownedAssessment(
      Request request, String rawId) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(rawId, name: 'assessment_id');
    return getOwnedAssessment(db, user, id);
  }

  Future<AssessmentRecord> visibleAssessment(
      Request request, String rawId) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(rawId, name: 'assessment_id');
    final assessment = await db.findVisibleAssessment(user.id, id);
    if (assessment == null) throw notFoundException('Assessment not found');
    return assessment;
  }

  /// Start an assessment, or return the account's in-progress one for this
  /// child. Returning the open assessment makes retries safe and lets the app
  /// resume it.
  Future<Response> handleStart(Request request) async {
    final user = await requireCurrentUser(request, db, security);
    final body = await readJsonObject(request);
    final data = validateAssessmentCreate(body);

    await getAccessibleChild(db, user, data.childId);
    final outcome = await db.startOrResumeAssessment(
      userId: user.id,
      childId: data.childId,
      assessmentType: data.assessmentType,
      ageGroup: data.ageGroup,
      session: data.session,
    );
    final assessment = outcome.assessment;
    if (!outcome.created && assessment.ageGroup != data.ageGroup) {
      throw conflictException(
        'An assessment for age group ${assessment.ageGroup ?? 'unknown'} is '
        'already in progress for this child. Complete or cancel it first.',
      );
    }
    return jsonResponse(
      assessment.toResponseJson(),
      statusCode: outcome.created ? 201 : 200,
    );
  }

  Future<Response> handleList(Request request) async {
    final user = await requireCurrentUser(request, db, security);
    final params = request.url.queryParameters;

    int? childId;
    final rawChildId = params['child_id'];
    if (rawChildId != null && rawChildId.isNotEmpty) {
      childId = parsePositiveIntId(rawChildId, name: 'child_id');
    }

    String? status;
    final rawStatus = params['status'];
    if (rawStatus != null && rawStatus.isNotEmpty) {
      if (!assessmentStatuses.contains(rawStatus)) {
        throw validationException(
          'status must be one of: ${assessmentStatuses.join(', ')}',
        );
      }
      status = rawStatus;
    }

    final list = await db.listOwnedAssessments(
      user.id,
      childId: childId,
      status: status,
    );
    // An open screening can only be continued by whoever started it.
    if (status == assessmentInProgress) {
      return jsonResponse([
        for (final a in list)
          if (a.userId == user.id) a.toResponseJson(),
      ]);
    }
    return jsonResponse([for (final a in list) a.toResponseJson()]);
  }

  router.post('$prefix/assessments/', handleStart);
  router.post('$prefix/assessments', handleStart);

  router.get('$prefix/assessments/', handleList);
  router.get('$prefix/assessments', handleList);

  router.get('$prefix/assessments/<assessmentId>', (
    Request request,
    String assessmentId,
  ) async {
    final assessment = await visibleAssessment(request, assessmentId);
    return jsonResponse(assessment.toResponseJson());
  });

  /// Move an assessment through in_progress -> completed | cancelled.
  /// Repeating the current status is accepted so retried requests are harmless.
  router.patch('$prefix/assessments/<assessmentId>/status', (
    Request request,
    String assessmentId,
  ) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(assessmentId, name: 'assessment_id');
    final body = await readJsonObject(request);
    final nextStatus = validateAssessmentStatusUpdate(body);

    final assessment = await getOwnedAssessment(db, user, id);
    if (nextStatus == assessment.status) {
      return jsonResponse(assessment.toResponseJson());
    }
    if (assessment.status != assessmentInProgress) {
      throw conflictException(
        'A ${assessment.status} assessment cannot change to $nextStatus',
      );
    }

    var setCompletedAt = false;
    if (nextStatus == assessmentCompleted) {
      final finished = {
        for (final activity in assessment.activities)
          if (activityFinishedStatuses.contains(activity.status))
            activity.activityKey,
      };
      final remaining = [
        for (final key in screeningActivityKeys)
          if (!finished.contains(key)) key,
      ];
      if (remaining.isNotEmpty) {
        throw conflictException(
          'All activities must be completed or skipped first. Remaining: '
          '${remaining.join(', ')}',
        );
      }
      setCompletedAt = true;
    }

    final updated = await db.updateAssessmentStatus(
      assessmentId: assessment.id,
      status: nextStatus,
      setCompletedAt: setCompletedAt,
    );
    return jsonResponse(updated.toResponseJson());
  });

  router.get('$prefix/assessments/<assessmentId>/activities', (
    Request request,
    String assessmentId,
  ) async {
    final assessment = await visibleAssessment(request, assessmentId);
    return jsonResponse([
      for (final a in assessment.activities) a.toResponseJson(),
    ]);
  });

  /// Create or update the status of one activity (idempotent).
  router.put('$prefix/assessments/<assessmentId>/activities/<activityKey>', (
    Request request,
    String assessmentId,
    String activityKey,
  ) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(assessmentId, name: 'assessment_id');
    final body = await readJsonObject(request);
    final nextStatus = validateActivityStatusUpdate(body);

    if (!screeningActivityKeys.contains(activityKey)) {
      throw validationException('Unknown activity');
    }

    final assessment = await getOwnedAssessment(db, user, id);
    _requireInProgress(assessment);

    if (nextStatus == activityCompleted) {
      final missing = await _missingForCompletion(db, assessment, activityKey);
      if (missing.isNotEmpty) {
        throw conflictException(
          'This module cannot be completed yet. Missing: ${missing.join('; ')}',
        );
      }
    }

    final saved = await db.upsertActivityStatus(
      assessmentId: assessment.id,
      activityKey: activityKey,
      status: nextStatus,
    );
    return jsonResponse(saved.toResponseJson());
  });

  /// Run the configured screening model for a completed assessment.
  router.post('$prefix/assessments/<assessmentId>/screening', (
    Request request,
    String assessmentId,
  ) async {
    final assessment = await ownedAssessment(request, assessmentId);
    final outcome = await runScreening(db, assessment, adapterProvider());
    return jsonResponse(
      outcome.result.toResponseJson(),
      statusCode: outcome.created ? 201 : 200,
    );
  });

  /// Questions, passages and stimuli of the assessment's age group and session.
  router.get('$prefix/assessments/<assessmentId>/content', (
    Request request,
    String assessmentId,
  ) async {
    final assessment = await visibleAssessment(request, assessmentId);
    return jsonResponse(
      sessionContent(_requireAgeGroup(assessment), _session(assessment)),
    );
  });

  router.get('$prefix/assessments/<assessmentId>/responses', (
    Request request,
    String assessmentId,
  ) async {
    final assessment = await visibleAssessment(request, assessmentId);
    final responses = await db.listResponses(assessment.id);
    return jsonResponse([for (final r in responses) r.toResponseJson()]);
  });

  /// Create or replace the recorded response for one item (idempotent).
  /// Multiple-choice items are marked automatically from the chosen option.
  router.put('$prefix/assessments/<assessmentId>/responses/<itemId>', (
    Request request,
    String assessmentId,
    String itemId,
  ) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(assessmentId, name: 'assessment_id');
    final update = validateItemResponseUpdate(await readJsonObject(request));
    final assessment = await getOwnedAssessment(db, user, id);
    _requireInProgress(assessment);
    final ageGroup = _requireAgeGroup(assessment);

    final session = _session(assessment);
    final items = phonologicalItems(ageGroup, session);
    final timed = timedItemIds(ageGroup, session);
    String activityKey;
    String? responseValue;
    String? mark;
    int? durationMs;

    final item = items[itemId];
    if (item != null) {
      activityKey = 'phonological';
      if (update.durationMs != null) {
        throw const ApiHttpException(422, 'This item is not timed');
      }
      if (item['type'] == multipleChoice && update.response != null) {
        final options = [
          for (final option in item['options'] as List)
            (option as Map)['text'] as String,
        ];
        if (!options.contains(update.response)) {
          throw const ApiHttpException(422, 'Unknown option');
        }
        responseValue = update.response;
        mark =
            update.response == item['expected'] ? markCorrect : markIncorrect;
      } else if (item['type'] == multipleChoice) {
        if (update.mark != markNotAttempted) {
          throw const ApiHttpException(
            422,
            'Choose an option or mark the item as not attempted',
          );
        }
        mark = markNotAttempted;
      } else {
        if (update.response != null) {
          throw const ApiHttpException(422, 'Open items take a mark only');
        }
        if (update.mark == null) {
          throw const ApiHttpException(422, 'A mark is required');
        }
        mark = update.mark;
      }
    } else if (memoryTrials(ageGroup, session)[itemId] case final expected?) {
      // The digits the child said, as typed; marked like multiple choice.
      activityKey = 'memory';
      final typed = update.response?.replaceAll(RegExp(r'[\s,-]'), '');
      if (update.durationMs != null ||
          (typed != null && !RegExp(r'^[0-9]{1,20}$').hasMatch(typed)) ||
          (typed == null &&
              update.mark != null &&
              update.mark != markNotAttempted)) {
        throw const ApiHttpException(
          422,
          'Enter the digits the child said, or mark the trial as not attempted',
        );
      }
      if (typed == null &&
          update.mark == null &&
          assessment.activities.any((a) =>
              a.activityKey == 'memory' && a.status == activityCompleted)) {
        throw conflictException('A completed module needs every trial');
      }
      responseValue = typed;
      // Neither digits nor a mark: the entry was cleared.
      mark = typed == null
          ? update.mark
          : (typed == expected ? markCorrect : markIncorrect);
    } else if (timed.containsKey(itemId)) {
      activityKey = timed[itemId]!;
      if (update.durationMs == null ||
          update.response != null ||
          (update.mark?.isNotEmpty ?? false)) {
        throw const ApiHttpException(422, 'Timed items take a duration only');
      }
      durationMs = update.durationMs;
    } else {
      throw notFoundException('Unknown item for this assessment');
    }

    _requireNotSkipped(assessment, activityKey);
    final remarks = update.remarks?.trim();
    final saved = await db.saveResponse(
      assessmentId: assessment.id,
      itemId: itemId,
      values: ItemResponseValues(
        activityKey: activityKey,
        response: responseValue,
        mark: mark,
        remarks: remarks == null || remarks.isEmpty ? null : remarks,
        durationMs: durationMs,
      ),
    );
    return jsonResponse(saved.toResponseJson());
  });

  router.get('$prefix/assessments/<assessmentId>/recordings', (
    Request request,
    String assessmentId,
  ) async {
    final assessment = await visibleAssessment(request, assessmentId);
    final recordings = await db.listRecordings(assessment.id);
    return jsonResponse([for (final r in recordings) r.toResponseJson()]);
  });

  /// Store the WAV recording of a module on disk, replacing an earlier one.
  router.put('$prefix/assessments/<assessmentId>/recordings/<activityKey>', (
    Request request,
    String assessmentId,
    String activityKey,
  ) async {
    if (!recordedActivities.contains(activityKey)) {
      throw const ApiHttpException(422, 'This activity is not recorded');
    }
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(assessmentId, name: 'assessment_id');
    final assessment = await getOwnedAssessment(db, user, id);
    _requireInProgress(assessment);
    _requireAgeGroup(assessment);
    _requireNotSkipped(assessment, activityKey);

    final child = await db.findChildById(assessment.childId);
    if (child == null) throw notFoundException('Child profile not found');
    if (!child.isDemo && child.audioConsentAt == null) {
      throw const ApiHttpException(
        403,
        'The parent/guardian has not consented to audio recording',
      );
    }
    final relative = recordingRelativePath(child, assessment, activityKey);

    // Receive into a temporary file first so a failed upload never damages a
    // saved recording.
    final tempDir = storage.tempDir;
    await tempDir.create(recursive: true);
    final suffix = Random.secure().nextInt(1 << 32).toRadixString(16);
    final temp = File('${tempDir.path}/upload-$suffix.part');
    try {
      final size = await receiveMultipartFile(
        request,
        temp,
        maxBytes: BackendConfig.maxRecordingBytes,
      );
      final durationMs = await wavDurationMs(temp);
      await storage.save(relative, temp);

      final saved = await db.saveRecording(
        assessmentId: assessment.id,
        activityKey: activityKey,
        filePath: relative,
        sizeBytes: size,
        durationMs: durationMs,
      );
      // A recording saved under an older folder layout is replaced, not kept twice.
      final replaced = saved.replacedPath;
      if (replaced != null) await storage.delete(replaced);
      return jsonResponse(saved.recording.toResponseJson());
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  });

  /// The words heard in the reading recording, for the assessor or the parent
  /// to check. Asked for once per recording, then kept in the database.
  router.post('$prefix/assessments/<assessmentId>/recordings/reading/words', (
    Request request,
    String assessmentId,
  ) async {
    final assessment = await visibleAssessment(request, assessmentId);
    final recording = (await db.listRecordings(assessment.id))
        .where((r) => r.activityKey == 'reading')
        .firstOrNull;
    if (recording == null) throw notFoundException('No reading recording');
    if (recording.transcript != null) {
      return jsonResponse(recording.toResponseJson());
    }
    final child = await db.findChildById(assessment.childId);
    if (child == null) throw notFoundException('Child profile not found');
    if (!child.allowsTranscripts) {
      throw const ApiHttpException(
        403,
        'The parent/guardian has not consented to speech to text',
      );
    }
    if (transcribe == null) {
      throw const ApiHttpException(
        503,
        'Speech to text is not set up on the server yet',
      );
    }
    final wav = recording.deletedAt == null
        ? await storage.read(recording.filePath)
        : null;
    if (wav == null) {
      throw notFoundException('The reading recording is no longer kept');
    }
    final List<HeardWord> words;
    try {
      words = await transcribe(wav);
    } on SpeechToTextException catch (error) {
      throw ApiHttpException(502, error.message);
    }
    final saved = await db.saveTranscript(recording, words);
    if (saved == null) {
      throw conflictException('The reading was recorded again. Try again.');
    }
    return jsonResponse(saved.toResponseJson());
  });

  const photoPath = '/assessments/<assessmentId>/photos';

  /// Which handwriting tasks have a photo.
  router.get('$prefix$photoPath', (
    Request request,
    String assessmentId,
  ) async {
    final assessment = await visibleAssessment(request, assessmentId);
    final photos = await db.listPhotos(assessment.id);
    return jsonResponse([for (final p in photos) p.toResponseJson()]);
  });

  /// One photo, as base64 JPEG.
  router.get('$prefix$photoPath/<itemId>', (
    Request request,
    String assessmentId,
    String itemId,
  ) async {
    final assessment = await visibleAssessment(request, assessmentId);
    final jpeg = await db.findPhoto(assessment.id, itemId);
    if (jpeg == null) throw notFoundException('Photo not found');
    return jsonResponse({'item_id': itemId, 'jpeg_base64': base64Encode(jpeg)});
  });

  /// Store the photo of one handwriting task, replacing an earlier one.
  router.put('$prefix$photoPath/<itemId>', (
    Request request,
    String assessmentId,
    String itemId,
  ) async {
    final assessment = await ownedAssessment(request, assessmentId);
    _requireInProgress(assessment);
    final tasks =
        timedItemIds(_requireAgeGroup(assessment), _session(assessment));
    if (tasks[itemId] != 'handwriting') {
      throw notFoundException('Unknown handwriting task');
    }
    _requireNotSkipped(assessment, 'handwriting');
    final child = await db.findChildById(assessment.childId);
    if (child == null) throw notFoundException('Child profile not found');
    if (!child.allowsPhotos) {
      throw const ApiHttpException(
        403,
        'The parent/guardian has not consented to handwriting photos',
      );
    }

    final tempDir = storage.tempDir;
    await tempDir.create(recursive: true);
    final suffix = Random.secure().nextInt(1 << 32).toRadixString(16);
    final temp = File('${tempDir.path}/photo-$suffix.part');
    try {
      await receiveMultipartFile(
        request,
        temp,
        maxBytes: BackendConfig.maxPhotoBytes,
      );
      final saved = await db.savePhoto(
        assessmentId: assessment.id,
        itemId: itemId,
        jpeg: await cleanPhoto(await temp.readAsBytes()),
      );
      return jsonResponse(saved.toResponseJson());
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  });

  /// Delete a photo for good, also after the assessment is finished. Whoever
  /// ran the assessment and the child's parent may do this. Repeating is harmless.
  router.delete('$prefix$photoPath/<itemId>', (
    Request request,
    String assessmentId,
    String itemId,
  ) async {
    final assessment = await visibleAssessment(request, assessmentId);
    await db.deletePhoto(assessment.id, itemId);
    return Response(204);
  });
}

void _requireInProgress(AssessmentRecord assessment) {
  if (assessment.status != assessmentInProgress) {
    throw conflictException(
      'Activities of a ${assessment.status} assessment cannot be changed',
    );
  }
}

/// Assessments from before sessions existed used the Session 1 questions.
String _session(AssessmentRecord assessment) => assessment.session ?? session1;

String _requireAgeGroup(AssessmentRecord assessment) {
  final ageGroup = assessment.ageGroup;
  if (ageGroup == null) {
    throw conflictException(
      'This assessment was started before age groups existed and has no test content.',
    );
  }
  return ageGroup;
}

/// A skipped module is closed: it takes no data until it is resumed.
void _requireNotSkipped(AssessmentRecord assessment, String activityKey) {
  for (final activity in assessment.activities) {
    if (activity.activityKey == activityKey &&
        activity.status == activitySkipped) {
      throw conflictException(
        'This module was skipped. Resume it before recording data.',
      );
    }
  }
}

/// What still has to be recorded before a module counts as completed.
Future<List<String>> _missingForCompletion(
  DatabaseStore db,
  AssessmentRecord assessment,
  String activityKey,
) async {
  final ageGroup = _requireAgeGroup(assessment);
  final session = _session(assessment);
  final responses = {
    for (final r in await db.listResponses(assessment.id)) r.itemId: r,
  };
  final recorded = {
    for (final r in await db.listRecordings(assessment.id)) r.activityKey,
  };
  final missing = <String>[];

  if (activityKey == 'phonological') {
    final unmarked = phonologicalItems(ageGroup, session)
        .keys
        .where((itemId) => responses[itemId]?.mark == null)
        .length;
    if (unmarked > 0) missing.add('$unmarked item(s) not marked');
  }

  if (activityKey == 'memory') {
    final empty = memoryTrials(ageGroup, session)
        .keys
        .where((itemId) => responses[itemId]?.mark == null)
        .length;
    if (empty > 0) missing.add('$empty number sequence(s) not entered');
  }

  timedItemIds(ageGroup, session).forEach((itemId, key) {
    if (key == activityKey && responses[itemId]?.durationMs == null) {
      missing.add('timer for $itemId');
    }
  });

  // Each handwriting task needs its photo, unless the parent did not consent.
  if (activityKey == 'handwriting') {
    final child = await db.findChildById(assessment.childId);
    if (child != null && child.allowsPhotos) {
      final photographed = {
        for (final p in await db.listPhotos(assessment.id)) p.itemId,
      };
      timedItemIds(ageGroup, session).forEach((itemId, key) {
        if (key == activityKey && !photographed.contains(itemId)) {
          missing.add('photo for $itemId');
        }
      });
    }
  }

  if (recordedActivities.contains(activityKey) &&
      !recorded.contains(activityKey)) {
    missing.add('audio recording');
  }
  return missing;
}
