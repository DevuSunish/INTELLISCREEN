import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/assessment_content.dart';
import 'api_client.dart';
import 'child_api_service.dart';

/// Changes made without internet, kept on the tablet until they can be sent.
///
/// Answers, timings and recordings are saved here when the server cannot be
/// reached, and uploaded later by [flush]. Later changes to the same item or
/// recording replace earlier ones. Everything is stored in one JSON file plus
/// the WAV files, so it survives closing the app.
class OfflineOutbox {
  OfflineOutbox({Directory? directory}) : _directory = directory;

  /// The outbox used by the app.
  static final OfflineOutbox shared = OfflineOutbox();

  Directory? _directory;
  List<Map<String, dynamic>>? _entries;
  bool _flushing = false;

  /// How many changes are waiting to upload.
  final ValueNotifier<int> pending = ValueNotifier(0);

  /// Reasons the server refused changes that were then dropped (for example
  /// the assessment was finished meanwhile). Shown once, then cleared.
  final List<String> dropped = [];

  Future<Directory> _dir() async {
    var dir = _directory;
    if (dir == null) {
      final base = await getApplicationDocumentsDirectory();
      dir = Directory('${base.path}/outbox');
    }
    await dir.create(recursive: true);
    return _directory = dir;
  }

  @visibleForTesting
  Future<Directory> directoryForTest() => _dir();

  Future<File> _file() async => File('${(await _dir()).path}/outbox.json');

  Future<List<Map<String, dynamic>>> _load() async {
    final loaded = _entries;
    if (loaded != null) return loaded;
    final file = await _file();
    var entries = <Map<String, dynamic>>[];
    if (await file.exists()) {
      try {
        entries = [
          for (final e in jsonDecode(await file.readAsString()) as List)
            Map<String, dynamic>.from(e as Map),
        ];
      } on FormatException {
        entries = [];
      }
    }
    pending.value = entries.length;
    return _entries = entries;
  }

  Future<void> _save() async {
    final entries = _entries ?? [];
    await (await _file()).writeAsString(jsonEncode(entries));
    pending.value = entries.length;
  }

  /// Loads what a previous run left behind, so the count is right at start-up.
  Future<void> restore() => _load();

  Future<int> countFor(int assessmentId) async =>
      (await _load()).where((e) => e['assessment_id'] == assessmentId).length;

  /// Keeps an answer or timing. An answer replaces the earlier answer and
  /// mark; other fields sent as null keep their earlier value.
  Future<void> addAnswer({
    required int assessmentId,
    required String itemId,
    String? response,
    ItemMark? mark,
    String? remarks,
    int? durationMs,
  }) async {
    final entries = await _load();
    final index = entries.indexWhere(
      (e) =>
          e['type'] == 'answer' &&
          e['assessment_id'] == assessmentId &&
          e['item_id'] == itemId,
    );
    final merged = <String, dynamic>{
      'type': 'answer',
      'assessment_id': assessmentId,
      'item_id': itemId,
      if (index != -1) ...entries[index],
      'remarks': ?remarks,
      'duration_ms': ?durationMs,
    };
    if (durationMs == null) {
      merged['response'] = response;
      merged['mark'] = mark?.apiValue;
    }
    if (index == -1) {
      entries.add(merged);
    } else {
      entries[index] = merged;
    }
    await _save();
  }

  /// Copies a finished recording into the outbox.
  Future<void> addRecording({
    required int assessmentId,
    required String activityKey,
    required String filePath,
  }) async {
    final entries = await _load();
    final folder = Directory('${(await _dir()).path}/audio');
    await folder.create(recursive: true);
    final copy = '${folder.path}/$assessmentId-$activityKey.wav';
    await File(filePath).copy(copy);
    entries.removeWhere(
      (e) =>
          e['type'] == 'recording' &&
          e['assessment_id'] == assessmentId &&
          e['activity_key'] == activityKey,
    );
    entries.add({
      'type': 'recording',
      'assessment_id': assessmentId,
      'activity_key': activityKey,
      'path': copy,
    });
    await _save();
  }

  /// Copies a handwriting photo into the outbox.
  Future<void> addPhoto({
    required int assessmentId,
    required String itemId,
    required String filePath,
  }) async {
    await removePhoto(assessmentId, itemId);
    final folder = Directory('${(await _dir()).path}/photos');
    await folder.create(recursive: true);
    // A new name each time: an earlier photo may be uploading right now.
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final copy = '${folder.path}/$assessmentId-$itemId-$stamp.jpg';
    await File(filePath).copy(copy);
    (await _load()).add({
      'type': 'photo',
      'assessment_id': assessmentId,
      'item_id': itemId,
      'path': copy,
    });
    await _save();
  }

  bool hasPhoto(int assessmentId, String itemId) => (_entries ?? const []).any(
    (e) =>
        e['type'] == 'photo' &&
        e['assessment_id'] == assessmentId &&
        e['item_id'] == itemId,
  );

  /// Drops a photo that is still waiting. True if there was one.
  Future<bool> removePhoto(int assessmentId, String itemId) async {
    final entries = await _load();
    final waiting = [
      for (final e in entries)
        if (e['type'] == 'photo' &&
            e['assessment_id'] == assessmentId &&
            e['item_id'] == itemId)
          e,
    ];
    for (final entry in waiting) {
      entries.remove(entry);
      await _deleteFile(entry['path'] as String);
    }
    if (waiting.isNotEmpty) await _save();
    return waiting.isNotEmpty;
  }

  /// Sends everything that is waiting, oldest first. Stops at the first
  /// network failure or sign-in problem and keeps the rest. Changes the server
  /// refuses for good (4xx) are dropped and noted in [dropped].
  Future<void> flush(ChildApiService api) async {
    if (_flushing) return;
    _flushing = true;
    try {
      final entries = await _load();
      while (entries.isNotEmpty) {
        final entry = entries.first;
        try {
          if (entry['type'] == 'answer') {
            await api.saveResponse(
              assessmentId: entry['assessment_id'] as int,
              itemId: entry['item_id'] as String,
              response: entry['response'] as String?,
              mark: ItemMarkApi.fromApi(entry['mark'] as String?),
              remarks: entry['remarks'] as String?,
              durationMs: entry['duration_ms'] as int?,
            );
          } else {
            final path = entry['path'] as String;
            if (!await File(path).exists()) {
              // Deleted meanwhile: nothing to send.
            } else if (entry['type'] == 'photo') {
              await api.uploadPhoto(
                assessmentId: entry['assessment_id'] as int,
                itemId: entry['item_id'] as String,
                filePath: path,
              );
            } else {
              await api.uploadRecording(
                assessmentId: entry['assessment_id'] as int,
                activityKey: entry['activity_key'] as String,
                filePath: path,
              );
            }
            await _deleteFile(path);
          }
        } on ApiException catch (error) {
          if (error.isNetworkError ||
              error.isUnauthorized ||
              (error.statusCode ?? 500) >= 500) {
            break;
          }
          dropped.add(error.message);
          if (entry['type'] != 'answer') {
            await _deleteFile(entry['path'] as String);
          }
        }
        // Not by position: the list may have changed during the upload.
        entries.remove(entry);
        await _save();
      }
    } finally {
      _flushing = false;
    }
  }

  Future<void> _deleteFile(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}
