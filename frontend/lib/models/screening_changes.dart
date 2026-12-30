import 'assessment_activity.dart';
import 'assessment_content.dart';
import 'progress.dart';

/// What was saved for one finished screening.
class ScreeningData {
  const ScreeningData(this.assessment, this.responses, this.recordings);

  final AssessmentSummary assessment;
  final List<SavedResponse> responses;
  final List<SavedRecording> recordings;
}

/// One thing measured in each screening, oldest first. Null: not recorded.
class Measure {
  const Measure(
    this.title,
    this.values, {
    this.seconds = false,
    this.unit = '',
  });

  final String title;
  final List<num?> values;

  /// The values are milliseconds.
  final bool seconds;
  final String unit;

  String show(num? value) => value == null
      ? '–'
      : seconds
      ? formatDuration(value.toInt())
      : '$value';

  /// The newest value compared with the one before it, in plain words and
  /// without judging it. Null when there is nothing to compare.
  String? get change {
    if (values.length < 2) return null;
    final (before, now) = (values[values.length - 2], values.last);
    if (before == null || now == null) return null;
    // Times are shown to a tenth of a second, so compare them that way.
    final difference = seconds
        ? ((now / 100).round() - (before / 100).round()) * 100
        : now - before;
    if (difference == 0) return 'Same as before';
    final size = show(difference.abs());
    if (seconds) return '$size ${difference < 0 ? 'faster' : 'slower'}';
    return '$size $unit ${difference > 0 ? 'more' : 'fewer'}'.replaceAll(
      '  ',
      ' ',
    );
  }
}

/// Finished screenings with the same questions. Only these can be compared:
/// another age group or session has other texts and more or fewer items.
class ScreeningSeries {
  const ScreeningSeries(this.ageGroup, this.session, this.dates, this.measures);

  final String ageGroup;
  final String session;
  final List<DateTime> dates;
  final List<Measure> measures;

  String get title => '${sessionLabel(session)} • ${ageGroupLabel(ageGroup)}';
}

/// How many screenings of a kind are shown.
const shownScreenings = 4;

/// The finished screenings worth loading, newest first.
List<AssessmentSummary> comparableScreenings(ChildProgress progress) {
  final count = <(String, String), int>{};
  return [
    for (final a in progress.history)
      if (a.status == AssessmentStatus.completed && a.ageGroup != null)
        if (count.update(
              (a.ageGroup!, a.session ?? 'S01'),
              (n) => n + 1,
              ifAbsent: () => 1,
            ) <=
            shownScreenings)
          a,
  ];
}

/// Puts screenings of the same kind side by side; the latest kind comes first.
List<ScreeningSeries> screeningSeries(List<ScreeningData> newestFirst) {
  final groups = <(String, String), List<ScreeningData>>{};
  for (final data in newestFirst) {
    final a = data.assessment;
    groups
        .putIfAbsent((a.ageGroup!, a.session ?? 'S01'), () => [])
        .insert(0, data);
  }
  return [
    for (final MapEntry(key: (ageGroup, session), value: screenings)
        in groups.entries)
      ScreeningSeries(
        ageGroup,
        session,
        [for (final s in screenings) s.assessment.createdAt],
        [
          for (final measure in [
            Measure('Copying time', [
              for (final s in screenings) _time(s, 'handwriting', '_COPY'),
            ], seconds: true),
            Measure('Dictation time', [
              for (final s in screenings) _time(s, 'handwriting', '_DICT'),
            ], seconds: true),
            Measure('Reading time (length of the recording)', [
              for (final s in screenings) _readingTime(s),
            ], seconds: true),
            Measure('Sound questions answered correctly', [
              for (final s in screenings) _correctSounds(s),
            ], unit: 'correct'),
            Measure('Naming time', [
              for (final s in screenings) _time(s, 'ran', ''),
            ], seconds: true),
            Measure('Longest number sequence remembered', [
              for (final s in screenings) _longestSequence(s),
            ], unit: 'digits'),
          ])
            if (measure.values.any((v) => v != null)) measure,
        ],
      ),
  ];
}

/// A skipped module has no value, even if something was recorded before.
Iterable<SavedResponse> _of(ScreeningData data, String activity) =>
    data.assessment.statusOf(activity) == ActivityStatus.completed
    ? data.responses.where((r) => r.activityKey == activity)
    : const [];

int? _time(ScreeningData data, String activity, String ending) =>
    _of(data, activity)
        .where((r) => r.itemId.endsWith(ending) && r.durationMs != null)
        .firstOrNull
        ?.durationMs;

int? _readingTime(ScreeningData data) =>
    data.assessment.statusOf('reading') == ActivityStatus.completed
    ? data.recordings
          .where((r) => r.activityKey == 'reading')
          .firstOrNull
          ?.durationMs
    : null;

int? _correctSounds(ScreeningData data) {
  final marked = _of(data, 'phonological').where((r) => r.mark != null);
  return marked.isEmpty
      ? null
      : marked.where((r) => r.mark == ItemMark.correct).length;
}

int? _longestSequence(ScreeningData data) {
  // Earlier assessments recorded memory instead of typing it.
  final marked = _of(data, 'memory').where((r) => r.mark != null);
  if (marked.isEmpty) return null;
  return marked
      .where((r) => r.mark == ItemMark.correct)
      .map((r) => r.response?.length ?? 0)
      .fold<int>(0, (longest, n) => n > longest ? n : longest);
}
