import 'json_utils.dart';

/// Age groups of the protocol; the assessor chooses one when starting.
const List<String> assessmentAgeGroups = ['5-7', '8-10', '11-13', '14-15'];

/// The age group whose questions suit a child, or null outside ages 5 to 15.
String? ageGroupForAge(int? age) {
  if (age == null) return null;
  for (final group in assessmentAgeGroups) {
    final [from, to] = group.split('-').map(int.parse).toList();
    if (age >= from && age <= to) return group;
  }
  return null;
}

/// Whole years between [birth] and [today].
int ageOn(DateTime birth, DateTime today) {
  final hadBirthday =
      today.month > birth.month ||
      (today.month == birth.month && today.day >= birth.day);
  return today.year - birth.year - (hadBirthday ? 0 : 1);
}

String ageGroupLabel(String ageGroup) =>
    'Ages ${ageGroup.replaceAll('-', '–')}';

/// The two sessions of the protocol, each with its own questions.
const List<String> assessmentSessions = ['S01', 'S02'];

/// Assessments from before sessions existed used Session 1.
String sessionLabel(String? session) =>
    session == 'S02' ? 'Session 2' : 'Session 1';

/// A handwriting task (copying or dictation) timed by the app.
class TimedTask {
  final String id;
  final String script;
  final String text;
  final String? note;

  const TimedTask({
    required this.id,
    required this.script,
    required this.text,
    this.note,
  });

  factory TimedTask.fromJson(Map<String, dynamic> json) => TimedTask(
    id: readString(json, 'id'),
    script: readString(json, 'script'),
    text: readString(json, 'text'),
    note: readOptionalString(json, 'note'),
  );
}

class ReadingContent {
  final String id;
  final String script;
  final String title;
  final String passage;

  const ReadingContent({
    required this.id,
    required this.script,
    required this.title,
    required this.passage,
  });

  factory ReadingContent.fromJson(Map<String, dynamic> json) => ReadingContent(
    id: readString(json, 'id'),
    script: readString(json, 'script'),
    title: readString(json, 'title'),
    passage: readString(json, 'passage'),
  );
}

class PhonologicalItem {
  final String id;
  final int number;
  final bool isMultipleChoice;
  final String question;
  final List<String> options;

  /// Null when the protocol gives no fixed answer and the assessor judges.
  final String? expected;
  final String? note;

  /// A letter to show to the child.
  final String? stimulus;

  const PhonologicalItem({
    required this.id,
    required this.number,
    required this.isMultipleChoice,
    required this.question,
    this.options = const [],
    this.expected,
    this.note,
    this.stimulus,
  });

  factory PhonologicalItem.fromJson(Map<String, dynamic> json) {
    final options = json['options'];
    return PhonologicalItem(
      id: readString(json, 'id'),
      number: readInt(json, 'number'),
      isMultipleChoice: readString(json, 'type') == 'multiple_choice',
      question: readString(json, 'question'),
      options: options == null
          ? const []
          : asJsonList(options)
                .map((option) => readString(asJsonMap(option), 'text'))
                .toList(),
      expected: readOptionalString(json, 'expected'),
      note: readOptionalString(json, 'note'),
      stimulus: readOptionalString(json, 'stimulus'),
    );
  }
}

class PhonologicalSection {
  final String title;
  final List<PhonologicalItem> items;

  const PhonologicalSection({required this.title, required this.items});

  factory PhonologicalSection.fromJson(Map<String, dynamic> json) =>
      PhonologicalSection(
        title: readString(json, 'title'),
        items: asJsonList(json['items'])
            .map((item) => PhonologicalItem.fromJson(asJsonMap(item)))
            .toList(),
      );
}

/// One RAN grid cell; pictures and colours have a [symbol] shown to the child.
class RanCell {
  final String label;
  final String? symbol;

  const RanCell({required this.label, this.symbol});

  String get display => symbol ?? label;

  factory RanCell.fromJson(Map<String, dynamic> json) => RanCell(
    label: readString(json, 'label'),
    symbol: readOptionalString(json, 'symbol'),
  );
}

class RanContent {
  final String id;
  final String script;
  final String goScript;
  final List<List<RanCell>> rows;

  const RanContent({
    required this.id,
    required this.script,
    required this.goScript,
    required this.rows,
  });

  factory RanContent.fromJson(Map<String, dynamic> json) => RanContent(
    id: readString(json, 'id'),
    script: readString(json, 'script'),
    goScript: readString(json, 'go_script'),
    rows: asJsonList(json['rows'])
        .map(
          (row) =>
              asJsonList(row)
                  .map((cell) => RanCell.fromJson(asJsonMap(cell)))
                  .toList(),
        )
        .toList(),
  );
}

class MemoryLevel {
  final String label;
  final List<List<int>> trials;

  const MemoryLevel({required this.label, required this.trials});

  factory MemoryLevel.fromJson(Map<String, dynamic> json) => MemoryLevel(
    label: readString(json, 'label'),
    trials: asJsonList(json['trials'])
        .map((trial) => asJsonList(trial).map((digit) => digit as int).toList())
        .toList(),
  );
}

class MemoryContent {
  final String condition;
  final String script;
  final List<MemoryLevel> levels;

  /// The child repeats the numbers in reverse order (Session 2).
  bool get backward => condition == 'BACKWARD';

  const MemoryContent({
    required this.condition,
    required this.script,
    required this.levels,
  });

  factory MemoryContent.fromJson(Map<String, dynamic> json) => MemoryContent(
    condition: readString(json, 'condition'),
    script: readString(json, 'script'),
    levels: asJsonList(json['levels'])
        .map((level) => MemoryLevel.fromJson(asJsonMap(level)))
        .toList(),
  );
}

/// Questions and stimuli of one assessment, as served by the backend.
class AssessmentContent {
  final String ageGroup;
  final String session;
  final String handwritingIntro;
  final TimedTask copy;
  final TimedTask dictation;
  final ReadingContent reading;
  final List<PhonologicalSection> phonological;
  final RanContent ran;
  final MemoryContent memory;

  const AssessmentContent({
    required this.ageGroup,
    required this.session,
    required this.handwritingIntro,
    required this.copy,
    required this.dictation,
    required this.reading,
    required this.phonological,
    required this.ran,
    required this.memory,
  });

  /// Item id of a digit-recall trial (positions from 0); the backend builds
  /// the same ids.
  String memoryItemId(int level, int trial) =>
      'MEM_${ageGroup}_${session}_L${level + 1}_T${trial + 1}';

  List<PhonologicalItem> get phonologicalItems => [
    for (final section in phonological) ...section.items,
  ];

  factory AssessmentContent.fromJson(Map<String, dynamic> json) {
    final handwriting = asJsonMap(json['handwriting']);
    return AssessmentContent(
      ageGroup: readString(json, 'age_group'),
      session: readString(json, 'session'),
      handwritingIntro: readString(handwriting, 'intro_script'),
      copy: TimedTask.fromJson(asJsonMap(handwriting['copy'])),
      dictation: TimedTask.fromJson(asJsonMap(handwriting['dictation'])),
      reading: ReadingContent.fromJson(asJsonMap(json['reading'])),
      phonological: asJsonList(asJsonMap(json['phonological'])['sections'])
          .map((section) => PhonologicalSection.fromJson(asJsonMap(section)))
          .toList(),
      ran: RanContent.fromJson(asJsonMap(json['ran'])),
      memory: MemoryContent.fromJson(asJsonMap(json['memory'])),
    );
  }
}

/// Assessor marking of a phonological item.
enum ItemMark { correct, incorrect, notAttempted }

extension ItemMarkApi on ItemMark {
  String get apiValue {
    switch (this) {
      case ItemMark.correct:
        return 'correct';
      case ItemMark.incorrect:
        return 'incorrect';
      case ItemMark.notAttempted:
        return 'not_attempted';
    }
  }

  String get label {
    switch (this) {
      case ItemMark.correct:
        return 'Correct';
      case ItemMark.incorrect:
        return 'Incorrect';
      case ItemMark.notAttempted:
        return 'Not attempted';
    }
  }

  static ItemMark? fromApi(String? value) {
    for (final mark in ItemMark.values) {
      if (mark.apiValue == value) return mark;
    }
    if (value == null) return null;
    throw FormatException('Unknown mark "$value"');
  }
}

/// What was saved for one item: a mark (and chosen option), or a duration.
class SavedResponse {
  final String itemId;
  final String activityKey;
  final String? response;
  final ItemMark? mark;
  final String? remarks;
  final int? durationMs;

  const SavedResponse({
    required this.itemId,
    required this.activityKey,
    this.response,
    this.mark,
    this.remarks,
    this.durationMs,
  });

  factory SavedResponse.fromJson(Map<String, dynamic> json) => SavedResponse(
    itemId: readString(json, 'item_id'),
    activityKey: readString(json, 'activity_key'),
    response: readOptionalString(json, 'response'),
    mark: ItemMarkApi.fromApi(readOptionalString(json, 'mark')),
    remarks: readOptionalString(json, 'remarks'),
    durationMs: readOptionalInt(json, 'duration_ms'),
  );
}

/// How the marked answers of each module came out, one line per module.
List<String> markSummaries(Iterable<SavedResponse> responses) => [
  for (final (key, title) in const [
    ('phonological', 'Phonological items'),
    ('memory', 'Number sequences'),
  ])
    if (responses.any((r) => r.activityKey == key && r.mark != null))
      '$title: ${[for (final mark in ItemMark.values) '${responses.where((r) => r.activityKey == key && r.mark == mark).length} ${mark.label.toLowerCase()}'].join(', ')}',
];

/// Metadata of a saved WAV recording; the file stays on the backend machine.
class SavedRecording {
  final String activityKey;
  final int sizeBytes;
  final int? durationMs;

  /// Changes when the activity is recorded again.
  final String? updatedAt;

  /// The words heard in it (reading only); null until converted.
  final List<HeardWord>? transcript;

  const SavedRecording({
    required this.activityKey,
    required this.sizeBytes,
    this.durationMs,
    this.updatedAt,
    this.transcript,
  });

  factory SavedRecording.fromJson(Map<String, dynamic> json) => SavedRecording(
    activityKey: readString(json, 'activity_key'),
    sizeBytes: readInt(json, 'size_bytes'),
    durationMs: readOptionalInt(json, 'duration_ms'),
    updatedAt: readOptionalString(json, 'updated_at'),
    transcript: json['transcript'] == null
        ? null
        : [
            for (final word in asJsonList(json['transcript']))
              HeardWord.fromJson(asJsonMap(word)),
          ],
  );
}

/// One word the speech-to-text service heard.
class HeardWord {
  final String word;

  /// The service was not sure of it. This says nothing about how the child read.
  final bool unsure;

  const HeardWord(this.word, {this.unsure = false});

  factory HeardWord.fromJson(Map<String, dynamic> json) {
    final confidence = json['confidence'];
    return HeardWord(
      readString(json, 'word'),
      unsure: confidence is num && confidence < 0.7,
    );
  }
}

/// A handwriting photo saved in the backend's database.
class SavedPhoto {
  final String itemId;
  final String updatedAt;

  const SavedPhoto({required this.itemId, required this.updatedAt});

  factory SavedPhoto.fromJson(Map<String, dynamic> json) => SavedPhoto(
    itemId: readString(json, 'item_id'),
    updatedAt: readString(json, 'updated_at'),
  );
}

String formatDuration(int milliseconds) {
  final seconds = milliseconds / 1000;
  final minutes = seconds ~/ 60;
  final rest = seconds - minutes * 60;
  return minutes > 0
      ? '${minutes}m ${rest.toStringAsFixed(1)}s'
      : '${rest.toStringAsFixed(1)}s';
}
