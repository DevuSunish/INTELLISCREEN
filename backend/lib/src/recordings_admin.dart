import 'db/store.dart';
import 'models/models.dart';
import 'storage/recording_storage.dart';

/// Deleting WAV recordings once their audio features have been extracted.
///
/// The extracted features are kept; only the audio files go. Until the model
/// is trusted, deletion happens in batches on command (`purge` with confirm),
/// so someone can check the features first. With [autoDelete] on, marking an
/// assessment as extracted deletes its recordings straight away.
class RecordingsAdmin {
  RecordingsAdmin(this.db, this.storage, {this.autoDelete = false});

  final DatabaseStore db;
  final RecordingStorage storage;
  final bool autoDelete;

  /// Marks completed assessments as extracted. Returns the ids marked now,
  /// and what was deleted if [autoDelete] is on.
  Future<({List<int> marked, List<AudioRecordingRecord> deleted})>
      markExtracted(List<int> assessmentIds) async {
    final marked = await db.markFeaturesExtracted(assessmentIds);
    final deleted =
        autoDelete ? await purge(confirm: true) : <AudioRecordingRecord>[];
    return (marked: marked, deleted: deleted);
  }

  /// Recordings of extracted assessments that are not deleted yet. Without
  /// [confirm] nothing is deleted: this only lists them.
  Future<List<AudioRecordingRecord>> purge({required bool confirm}) async {
    final recordings = await db.listPurgeableRecordings();
    if (!confirm) return recordings;
    for (final recording in recordings) {
      await storage.delete(recording.filePath);
      await db.markRecordingDeleted(recording.id);
    }
    return recordings;
  }
}
