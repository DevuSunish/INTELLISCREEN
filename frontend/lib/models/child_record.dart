import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../services/child_names.dart';
import 'assessment_content.dart';
import 'adaptive.dart';
import 'progress.dart';

export 'assessment_activity.dart';
export 'assessment_content.dart';
export 'progress.dart';

/// Presentation-only details for the four demonstration profiles.
///
/// These are not stored in the backend; they are matched to backend profiles by
/// participant code. Ids, ages and registration dates come from the backend.
class DemoPresentation {
  final String name;
  final String grade;
  final String gender;
  final DateTime dateOfBirth;
  final String notes;

  const DemoPresentation({
    required this.name,
    required this.grade,
    required this.gender,
    required this.dateOfBirth,
    required this.notes,
  });
}

final Map<String, DemoPresentation> demoPresentations = {
  'demo-1': DemoPresentation(
    name: 'Leo M. (Demo Profile)',
    grade: 'Grade 2',
    gender: 'Male',
    dateOfBirth: DateTime(2019, 4, 12),
    notes: 'Demonstrates strong oral comprehension. Needs gentle pacing with b/d letter orientation.',
  ),
  'demo-2': DemoPresentation(
    name: 'Maya S. (Demo Profile)',
    grade: 'Grade 1',
    gender: 'Female',
    dateOfBirth: DateTime(2020, 7, 24),
    notes: 'Shows hesitation during rapid naming drills; reports hand tiredness during handwriting tasks.',
  ),
  'demo-3': DemoPresentation(
    name: 'Sam T. (Demo Profile)',
    grade: 'Kindergarten',
    gender: 'Prefer not to say',
    dateOfBirth: DateTime(2021, 2, 10),
    notes: 'Initial kindergarten baseline screening scheduled. Enjoys rhyming games and listening to stories.',
  ),
  'demo-4': DemoPresentation(
    name: 'Zoe K. (Demo Profile)',
    grade: 'Grade 3',
    gender: 'Female',
    dateOfBirth: DateTime(2018, 11, 5),
    notes: 'Consistent phonological decoding. Continues practicing fluid cursive stroke connections.',
  ),
};

/// A learner profile shown in the app: a backend profile plus presentation details.
/// All records in this demo are strictly illustrative and non-diagnostic.
class ChildRecord {
  /// Database id assigned by the backend; used for every API request.
  final int backendId;
  final String participantCode;
  final String name;
  final int? age;
  final DateTime? dateOfBirth;
  final String grade;
  final String gender;
  final String? notes;
  final DateTime? registeredDate;
  final bool isDemoRecord;

  /// Whether the signed-in account is this child's parent.
  final bool isOwner;

  /// When the parent/guardian consented to audio recording; null if not yet.
  /// Demo profiles never need consent.
  final DateTime? audioConsentAt;

  /// The same for photos of the child's handwriting.
  final DateTime? photoConsentAt;

  /// The same for turning the reading recording into words with Deepgram.
  final DateTime? transcriptConsentAt;

  const ChildRecord({
    required this.backendId,
    required this.participantCode,
    required this.name,
    this.age,
    this.dateOfBirth,
    required this.grade,
    required this.gender,
    this.notes,
    this.registeredDate,
    this.isDemoRecord = true,
    this.isOwner = true,
    this.audioConsentAt,
    this.photoConsentAt,
    this.transcriptConsentAt,
  });

  bool get canRecordAudio => isDemoRecord || audioConsentAt != null;
  bool get canTakePhotos => isDemoRecord || photoConsentAt != null;
  bool get canTranscribe => isDemoRecord || transcriptConsentAt != null;

  /// Maps a backend profile to the UI, adding demo presentation details if known.
  factory ChildRecord.fromBackend(
    BackendChild child, {
    String? localName,
    DateTime? localBirthDate,
  }) {
    final presentation = child.isDemo
        ? demoPresentations[child.participantCode]
        : null;
    return ChildRecord(
      backendId: child.id,
      participantCode: child.participantCode,
      name: presentation?.name ?? localName ?? child.participantCode,
      // A known date of birth keeps the age, and so the questions, current.
      age: localBirthDate == null
          ? child.ageYears
          : ageOn(localBirthDate, DateTime.now()),
      dateOfBirth: presentation?.dateOfBirth ?? localBirthDate,
      grade: presentation?.grade ?? child.grade ?? 'Grade not recorded',
      gender: presentation?.gender ?? child.gender ?? 'Not recorded',
      notes: presentation?.notes,
      registeredDate: child.createdAt,
      isDemoRecord: child.isDemo,
      isOwner: child.isOwner,
      audioConsentAt: child.audioConsentAt,
      photoConsentAt: child.photoConsentAt,
      transcriptConsentAt: child.transcriptConsentAt,
    );
  }

  /// Whether this device knows the child's name (it may only know the code).
  bool get hasName => name != participantCode;

  String get ageLabel => age == null ? 'Age not recorded' : 'Age $age yrs';
}

enum LoadState { idle, loading, ready, error }

/// Child profiles and their saved progress, loaded from the backend.
class ChildrenStore extends ChangeNotifier {
  ChildrenStore({this._api});

  final ChildApiService? _api;
  ChildApiService get api => _api ?? ChildApiService();

  List<ChildRecord> _children = const [];
  Map<int, ChildProgress> _progress = const {};
  Map<int, AdaptiveChild> _adaptive = const {};
  String? _adaptiveError;
  LoadState _state = LoadState.idle;
  String? _error;

  List<ChildRecord> get children => List.unmodifiable(_children);
  int get count => _children.length;
  LoadState get state => _state;
  String? get error => _error;

  ChildProgress? progressFor(ChildRecord child) => _progress[child.backendId];

  AdaptiveChild? adaptiveFor(ChildRecord child) => _adaptive[child.backendId];

  /// Set when only the adaptive tests failed to load; the rest is usable.
  String? get adaptiveError => _adaptiveError;

  /// New adaptive tests of all children, for the number on the tab.
  int get newAdaptiveTests =>
      _adaptive.values.fold(0, (sum, child) => sum + child.open.length);

  int get completedAssessmentCount => _progress.values.fold(
    0,
    (sum, progress) => sum + progress.completedAssessments,
  );

  int get inProgressAssessmentCount => _progress.values.fold(
    0,
    (sum, progress) => sum + progress.inProgressAssessments,
  );

  int get resultCount => _progress.values.fold(
    0,
    (sum, progress) => sum + progress.resultsAvailable,
  );

  static Future<ChildRecord> _record(BackendChild child) async =>
      ChildRecord.fromBackend(
        child,
        localName: await ChildNames.shared.read(child.id),
        localBirthDate: await ChildNames.shared.readBirthDate(child.id),
      );

  /// Saves a child's name on this device and returns the updated profile.
  Future<ChildRecord> rename(ChildRecord child, String name) async {
    await ChildNames.shared.save(child.backendId, name);
    await load();
    return _children.firstWhere(
      (c) => c.backendId == child.backendId,
      orElse: () => child,
    );
  }

  /// Saves a child's date of birth on this device and returns the profile.
  Future<ChildRecord> setBirthDate(ChildRecord child, DateTime date) async {
    await ChildNames.shared.saveBirthDate(child.backendId, date);
    await load();
    return _children.firstWhere(
      (c) => c.backendId == child.backendId,
      orElse: () => child,
    );
  }

  /// Loads the profiles and each child's progress. Safe to call repeatedly.
  Future<void> load() async {
    if (_state == LoadState.loading) return;
    _state = LoadState.loading;
    _error = null;
    notifyListeners();

    try {
      final profiles = await api.getChildren();
      final children = [for (final profile in profiles) await _record(profile)];
      final (progress, adaptive) = await (
        Future.wait(children.map((child) => api.getProgress(child.backendId))),
        _loadAdaptive(),
      ).wait;
      _children = children;
      _progress = {for (final item in progress) item.childId: item};
      _adaptive = {for (final item in adaptive) item.childId: item};
      _state = LoadState.ready;
    } on ParallelWaitError<dynamic, dynamic> catch (error) {
      final (AsyncError? first, AsyncError? second) = error.errors;
      final cause = (first ?? second)?.error;
      if (cause is! ApiException) rethrow;
      _state = LoadState.error;
      _error = cause.message;
    } on ApiException catch (error) {
      _state = LoadState.error;
      _error = error.message;
    }
    notifyListeners();
  }

  Future<List<AdaptiveChild>> _loadAdaptive() async {
    _adaptiveError = null;
    if (!adaptiveReady) return const [];
    try {
      return await api.getAdaptive();
    } on ApiException catch (error) {
      _adaptiveError = error.message;
      return const [];
    }
  }

  /// Records or withdraws the guardian's consent to audio recording or to
  /// handwriting photos, and returns the updated profile.
  Future<ChildRecord> setConsent(
    ChildRecord child, {
    bool? audio,
    bool? photo,
    bool? transcript,
  }) async {
    final saved = await api.setConsent(
      child.backendId,
      audio: audio,
      photo: photo,
      transcript: transcript,
    );
    final updated = await _record(saved);
    _children = [
      for (final c in _children) c.backendId == child.backendId ? updated : c,
    ];
    notifyListeners();
    return updated;
  }

  /// Deletes a child's profile, assessments and recordings on the server.
  Future<void> deleteChild(ChildRecord child) async {
    await api.deleteChild(child.backendId);
    await _forget(child);
  }

  /// Takes an invited child off the assessor's list; the parent keeps all data.
  Future<void> leaveChild(ChildRecord child) async {
    await api.leaveChild(child.backendId);
    await _forget(child);
  }

  Future<void> _forget(ChildRecord child) async {
    await ChildNames.shared.remove(child.backendId);
    _children = [
      for (final c in _children)
        if (c.backendId != child.backendId) c,
    ];
    _progress = {..._progress}..remove(child.backendId);
    _adaptive = {..._adaptive}..remove(child.backendId);
    notifyListeners();
  }

  /// Reloads one child's progress from the backend; errors are rethrown.
  Future<ChildProgress> refreshProgress(ChildRecord child) async {
    final progress = await api.getProgress(child.backendId);
    _progress = {..._progress, child.backendId: progress};
    notifyListeners();
    return progress;
  }

  /// Forgets all loaded data, e.g. after signing out.
  void clear() {
    _children = const [];
    _progress = const {};
    _adaptive = const {};
    _adaptiveError = null;
    _state = LoadState.idle;
    _error = null;
    notifyListeners();
  }
}

/// Global shared instance for the current application session.
final ChildrenStore childrenStore = ChildrenStore();
