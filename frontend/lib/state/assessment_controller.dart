import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../models/child_record.dart';
import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../services/offline_outbox.dart';

/// State of the assessment workflow for one child, backed by the API.
///
/// Every change is sent to the backend first; local state only reflects what
/// the backend confirmed. Action methods throw [ApiException] on failure.
class AssessmentController extends ChangeNotifier {
  AssessmentController({
    required this.child,
    ChildApiService? api,
    OfflineOutbox? outbox,
  }) : _api = api ?? ChildApiService(),
       _outbox = outbox ?? OfflineOutbox.shared {
    // A waiting photo may upload in the background.
    _outbox.pending.addListener(notifyListeners);
  }

  @override
  void dispose() {
    _outbox.pending.removeListener(notifyListeners);
    _disposed = true;
    super.dispose();
  }

  final OfflineOutbox _outbox;
  bool _disposed = false;

  /// Sends changes made offline. Anything still waiting afterwards blocks the
  /// steps that need the server to see all the data.
  Future<void> _requireOutboxEmpty() async {
    final id = _assessment?.id;
    if (id == null) return;
    await _outbox.flush(_api);
    final waiting = await _outbox.countFor(id);
    if (waiting > 0) {
      throw ApiException(
        '$waiting change${waiting == 1 ? ' is' : 's are'} waiting to upload. '
        'Connect to the internet and try again.',
        isNetworkError: true,
      );
    }
  }

  final ChildRecord child;
  final ChildApiService _api;

  List<AssessmentActivity> get activities => ScreeningActivities.all;

  AssessmentSummary? _assessment;
  AssessmentContent? _content;
  Map<String, SavedResponse> _responses = const {};
  Map<String, SavedRecording> _recordings = const {};
  Map<String, SavedPhoto> _photos = const {};

  /// Photos taken without internet, by task: shown from memory.
  Map<String, Uint8List> _waitingPhotos = const {};
  bool _loading = false;
  bool _busy = false;
  String? _loadError;

  /// The in-progress (or just finished) assessment, if any.
  AssessmentSummary? get assessment => _assessment;

  /// Questions of the active assessment's age group.
  AssessmentContent? get content => _content;
  bool get loading => _loading;
  bool get busy => _busy;
  String? get loadError => _loadError;

  bool get hasActiveAssessment =>
      _assessment?.status == AssessmentStatus.inProgress;

  ActivityStatus statusOf(String activityKey) =>
      _assessment?.statusOf(activityKey) ?? ActivityStatus.notStarted;

  /// A module's data can be recorded while the assessment runs and it is not skipped.
  bool canRecord(String activityKey) =>
      hasActiveAssessment &&
      !_busy &&
      statusOf(activityKey) != ActivityStatus.skipped;

  SavedResponse? responseFor(String itemId) => _responses[itemId];
  SavedRecording? recordingFor(String activityKey) => _recordings[activityKey];

  /// The server refused photos: consent was withdrawn since the child loaded.
  bool _photosRefused = false;

  /// Handwriting is photographed only with the parent's consent.
  bool get photosAllowed => child.canTakePhotos && !_photosRefused;

  /// The task's photo still has to be taken before going on.
  bool needsPhoto(String itemId) =>
      hasActiveAssessment && photosAllowed && photoVersion(itemId) == null;

  /// Changes whenever the task's photo does; null when there is none.
  Object? photoVersion(String itemId) =>
      _waitingPhotos[itemId] ?? _photos[itemId]?.updatedAt;

  /// Not yet uploaded.
  bool photoWaiting(String itemId) =>
      _assessment != null && _outbox.hasPhoto(_assessment!.id, itemId);

  Future<Uint8List> loadPhoto(String itemId) async =>
      _waitingPhotos[itemId] ?? await _api.getPhoto(_assessment!.id, itemId);

  int get completedCount => _assessment?.completedActivityCount ?? 0;

  /// Modules completed or skipped.
  int get finishedCount => _assessment?.finishedActivityCount ?? 0;

  bool get allActivitiesFinished => finishedCount == activities.length;

  String get statusLabel => _assessment?.status.label ?? 'Not Started';

  /// Resumes the account's in-progress assessment for this child, if any.
  Future<void> load() async {
    _loading = true;
    _loadError = null;
    notifyListeners();
    try {
      await _outbox.flush(_api);
      _assessment = await _api.findActiveAssessment(child.backendId);
      await _loadAssessmentData();
    } on ApiException catch (error) {
      _loadError = error.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> start(String ageGroup, {String session = 'S01'}) =>
      _run(() async {
        _assessment = await _api.startAssessment(
          child.backendId,
          ageGroup,
          session: session,
        );
        await _loadAssessmentData();
      });

  Future<void> _loadAssessmentData() async {
    final current = _assessment;
    if (current == null || current.ageGroup == null) {
      _content = null;
      _responses = const {};
      _confirmed = const {};
      _recordings = const {};
      _photos = const {};
      _waitingPhotos = const {};
      return;
    }
    final results = await Future.wait([
      _api.getContent(current.id),
      _api.getResponses(current.id),
      _api.getRecordings(current.id),
      _api.getPhotos(current.id),
    ]);
    _content = results[0] as AssessmentContent;
    _responses = {
      for (final response in results[1] as List<SavedResponse>)
        response.itemId: response,
    };
    _confirmed = _responses;
    _recordings = {
      for (final recording in results[2] as List<SavedRecording>)
        recording.activityKey: recording,
    };
    _photos = {
      for (final photo in results[3] as List<SavedPhoto>) photo.itemId: photo,
    };
    _waitingPhotos = const {};
  }

  // Answers (marks, chosen options, remarks) are shown at once and saved in the
  // background so the assessor never waits for the network. Different items are
  // saved in parallel; changes to the same item are sent in order.
  // [_confirmed] holds what the backend has accepted.
  Map<String, SavedResponse> _confirmed = const {};
  final Map<String, Future<void>> _answerQueues = {};
  final Map<String, int> _answerVersion = {};
  int _pendingAnswers = 0;

  /// True while answers are still being sent to the backend.
  bool get savingAnswers => _pendingAnswers > 0;

  /// Shows an answer (phonological, or typed digits) immediately and saves it in the background.
  ///
  /// The returned future completes when it is saved; on failure the item goes
  /// back to its last saved value and the [ApiException] is rethrown.
  Future<void> saveAnswer(
    String itemId, {
    String activityKey = 'phonological',
    String? response,
    ItemMark? mark,
    String? remarks,
  }) {
    final current = _requireActive();
    final trimmed = remarks?.trim();
    final previous = _responses[itemId];
    _responses = {
      ..._responses,
      itemId: SavedResponse(
        itemId: itemId,
        activityKey: activityKey,
        response: response,
        // A multiple-choice mark is set by the backend once the answer is saved.
        mark: response == null
            ? mark
            : (previous?.response == response ? previous?.mark : null),
        remarks: trimmed == null || trimmed.isEmpty ? null : trimmed,
      ),
    };
    _markStarted(activityKey);
    final version = (_answerVersion[itemId] ?? 0) + 1;
    _answerVersion[itemId] = version;
    _pendingAnswers++;
    notifyListeners();

    final previousSave = _answerQueues[itemId] ?? Future<void>.value();
    final save = previousSave.then((_) async {
      try {
        // Changed again while waiting: only the newest is sent.
        if (_answerVersion[itemId] != version) return;
        final saved = await _api.saveResponse(
          assessmentId: current.id,
          itemId: itemId,
          response: response,
          mark: mark,
          remarks: remarks,
        );
        _confirmed = {..._confirmed, itemId: saved};
        if (_answerVersion[itemId] == version) {
          _responses = {..._responses, itemId: saved};
        }
      } on ApiException catch (error) {
        if (error.isNetworkError) {
          // No internet: keep the answer on the tablet and send it later.
          await _outbox.addAnswer(
            assessmentId: current.id,
            itemId: itemId,
            response: response,
            mark: mark,
            remarks: remarks,
          );
          return;
        }
        // Only the newest change of an item decides what is shown.
        if (_answerVersion[itemId] == version) {
          final confirmed = _confirmed[itemId];
          _responses = confirmed == null
              ? (Map.of(_responses)..remove(itemId))
              : {..._responses, itemId: confirmed};
        }
        rethrow;
      } finally {
        _pendingAnswers--;
        notifyListeners();
      }
    });
    _answerQueues[itemId] = save.catchError((_) {});
    return save;
  }

  /// Completes when every answer sent so far has been saved or has failed.
  Future<void> _answersSettled() => Future.wait(_answerQueues.values.toList());

  Future<void> setActivityStatus(String activityKey, ActivityStatus status) =>
      _run(() async {
        // Answers still being saved must reach the backend first, so that
        // completing a module is checked against everything that was marked.
        await _answersSettled();
        await _requireOutboxEmpty();
        final current = _requireActive();
        final saved = await _api.setActivityStatus(
          assessmentId: current.id,
          activityKey: activityKey,
          status: status,
        );
        _assessment = current.copyWithActivity(activityKey, saved);
      });

  Future<void> saveResponse(
    String itemId, {
    String? response,
    ItemMark? mark,
    String? remarks,
    int? durationMs,
  }) => _run(() async {
    final current = _requireActive();
    try {
      final saved = await _api.saveResponse(
        assessmentId: current.id,
        itemId: itemId,
        response: response,
        mark: mark,
        remarks: remarks,
        durationMs: durationMs,
      );
      _responses = {..._responses, itemId: saved};
      _confirmed = {..._confirmed, itemId: saved};
      _markStarted(saved.activityKey);
    } on ApiException catch (error) {
      if (!error.isNetworkError) rethrow;
      // No internet: keep it on the tablet and send it later.
      await _outbox.addAnswer(
        assessmentId: current.id,
        itemId: itemId,
        response: response,
        mark: mark,
        remarks: remarks,
        durationMs: durationMs,
      );
    }
  });

  /// Uploads a finished WAV file and removes the local temporary copy.
  Future<void> uploadRecording(String activityKey, String filePath) =>
      _run(() async {
        final current = _requireActive();
        try {
          final saved = await _api.uploadRecording(
            assessmentId: current.id,
            activityKey: activityKey,
            filePath: filePath,
          );
          _recordings = {..._recordings, activityKey: saved};
        } on ApiException catch (error) {
          if (!error.isNetworkError) rethrow;
          // No internet: keep the recording on the tablet and upload it later.
          await _outbox.addRecording(
            assessmentId: current.id,
            activityKey: activityKey,
            filePath: filePath,
          );
        }
        _markStarted(activityKey);
        try {
          await File(filePath).parent.delete(recursive: true);
        } on FileSystemException {
          // Only a temporary copy; the backend has the recording.
        }
      });

  /// Gets the words heard in the reading recording. It runs beside other work,
  /// so the assessor can go on meanwhile.
  Future<void> transcribeReading() async {
    final before = _recordings['reading'];
    final saved = await _api.transcribeReading(_assessment!.id);
    // Recorded again in the meantime: these words are not of that recording.
    if (_disposed || !identical(_recordings['reading'], before)) return;
    _recordings = {..._recordings, 'reading': saved};
    notifyListeners();
  }

  /// Saves the photo of one handwriting task and removes the temporary file.
  Future<void> savePhoto(String itemId, String filePath) => _run(() async {
    final current = _requireActive();
    final file = File(filePath);
    try {
      final saved = await _api.uploadPhoto(
        assessmentId: current.id,
        itemId: itemId,
        filePath: filePath,
      );
      await _outbox.removePhoto(current.id, itemId);
      _photos = {..._photos, itemId: saved};
      _waitingPhotos = Map.of(_waitingPhotos)..remove(itemId);
    } on ApiException catch (error) {
      if (error.statusCode == 403) _photosRefused = true;
      if (!error.isNetworkError) rethrow;
      // No internet: keep the photo on the tablet and upload it later.
      await _outbox.addPhoto(
        assessmentId: current.id,
        itemId: itemId,
        filePath: filePath,
      );
      _waitingPhotos = {..._waitingPhotos, itemId: await file.readAsBytes()};
    }
    _markStarted('handwriting');
    try {
      await file.delete();
    } on FileSystemException {
      // Only a temporary copy.
    }
  });

  /// Deletes a task's photo from this device and from the database.
  Future<void> deletePhoto(String itemId) => _run(() async {
    final current = _assessment!;
    final wasWaiting = await _outbox.removePhoto(current.id, itemId);
    if (wasWaiting) {
      _waitingPhotos = Map.of(_waitingPhotos)..remove(itemId);
    }
    try {
      await _api.deletePhoto(current.id, itemId);
    } on ApiException catch (error) {
      // Never reached the server, so there is nothing to delete there.
      if (error.isNetworkError && wasWaiting && _photos[itemId] == null) return;
      rethrow;
    }
    _photos = Map.of(_photos)..remove(itemId);
    _waitingPhotos = Map.of(_waitingPhotos)..remove(itemId);
  });

  /// Mirrors the backend, which moves a module to in progress when data is saved.
  void _markStarted(String activityKey) {
    final current = _assessment!;
    if (current.statusOf(activityKey) == ActivityStatus.notStarted) {
      _assessment = current.copyWithActivity(
        activityKey,
        ActivityStatus.inProgress,
      );
    }
  }

  AssessmentSummary _requireActive() {
    final current = _assessment;
    if (current == null || current.status != AssessmentStatus.inProgress) {
      throw const ApiException(
        'Start the assessment before recording activity progress.',
      );
    }
    return current;
  }

  Future<void> complete() => _setAssessmentStatus(AssessmentStatus.completed);

  Future<void> cancel() => _setAssessmentStatus(AssessmentStatus.cancelled);

  Future<void> _setAssessmentStatus(AssessmentStatus status) => _run(() async {
    await _answersSettled();
    await _requireOutboxEmpty();
    final current = _assessment;
    if (current == null) {
      throw const ApiException('There is no assessment in progress.');
    }
    _assessment = await _api.updateAssessmentStatus(
      assessmentId: current.id,
      status: status,
    );
  });

  /// Runs one request at a time so repeated taps cannot send duplicates.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      await action();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
