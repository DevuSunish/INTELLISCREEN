import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'json_utils.dart';

/// Off until the project's own questions and training methods are in. The
/// Adaptive tab then says that it is coming, and nothing of it is loaded or
/// shown in Progress and the report. A variable, so that tests can turn it on.
bool adaptiveReady = false;

/// The kinds of adaptive test. They are practice and not part of the screening.
enum AdaptiveSkill {
  memory('Number memory', 'Repeat numbers', Icons.pin_outlined),
  sounds('Word sounds', 'Rhymes and sounds in words', Icons.hearing_rounded),
  reading('Reading words', 'Read words aloud', Icons.menu_book_rounded),
  spelling('Spelling', 'Write words that are read out', Icons.edit_rounded);

  const AdaptiveSkill(this.title, this.about, this.icon);

  final String title;
  final String about;
  final IconData icon;

  Color get color => switch (this) {
    memory => AppColors.surfaceSky,
    sounds => AppColors.peach,
    reading => AppColors.spark,
    spelling => AppColors.pink,
  };

  static AdaptiveSkill parse(String value) => values.firstWhere(
    (s) => s.name == value,
    orElse: () => throw FormatException('Unknown adaptive test "$value"'),
  );
}

/// A finished adaptive test.
class AdaptiveResult {
  const AdaptiveResult({
    required this.skill,
    required this.startLevel,
    required this.endLevel,
    required this.correct,
    required this.questions,
    required this.date,
  });

  final AdaptiveSkill skill;
  final int startLevel;
  final int endLevel;
  final int correct;
  final int questions;
  final DateTime date;

  factory AdaptiveResult.fromJson(Map<String, dynamic> json) => AdaptiveResult(
    skill: AdaptiveSkill.parse(readString(json, 'skill')),
    startLevel: readInt(json, 'start_level'),
    endLevel: readInt(json, 'end_level'),
    correct: readInt(json, 'correct'),
    questions: readInt(json, 'questions'),
    date: DateTime.parse(readString(json, 'created_at')).toLocal(),
  );
}

/// The new and finished adaptive tests of one child.
class AdaptiveChild {
  const AdaptiveChild({
    required this.childId,
    required this.screened,
    required this.open,
    required this.done,
    this.trained = const [],
  });

  final int childId;

  /// A screening was finished; only then do tests appear.
  final bool screened;
  final List<AdaptiveSkill> open;

  /// Oldest first.
  final List<AdaptiveResult> done;

  /// Finished trainings, oldest first. They do not change a level.
  final List<AdaptiveResult> trained;

  /// Where the next test of [skill] begins; null before the first test.
  int? levelOf(AdaptiveSkill skill) =>
      done.where((d) => d.skill == skill).lastOrNull?.endLevel;

  factory AdaptiveChild.fromJson(Map<String, dynamic> json) => AdaptiveChild(
    childId: readInt(json, 'child_id'),
    screened: json['screened'] == true,
    open: [for (final s in asJsonList(json['open'])) AdaptiveSkill.parse('$s')],
    done: [
      for (final d in asJsonList(json['done']))
        AdaptiveResult.fromJson(asJsonMap(d)),
    ],
    trained: [
      for (final d in asJsonList(json['trained'] ?? const <Object>[]))
        AdaptiveResult.fromJson(asJsonMap(d)),
    ],
  );
}

typedef AdaptiveQuestion = ({String ask, String answer});

/// What the server sends to begin a test.
class AdaptiveTest {
  const AdaptiveTest({
    required this.skill,
    required this.level,
    required this.levels,
    required this.questions,
    required this.firstDigits,
    required this.bank,
  });

  final AdaptiveSkill skill;
  final int level;
  final int levels;
  final int questions;
  final int firstDigits;

  /// The questions of each level; empty for number memory.
  final List<List<AdaptiveQuestion>> bank;

  factory AdaptiveTest.fromJson(Map<String, dynamic> json) => AdaptiveTest(
    skill: AdaptiveSkill.parse(readString(json, 'skill')),
    level: readInt(json, 'level'),
    levels: readInt(json, 'levels'),
    questions: readInt(json, 'questions'),
    firstDigits: readInt(json, 'first_digits'),
    bank: [
      for (final level in asJsonList(json['bank']))
        [
          for (final q in asJsonList(level).map(asJsonMap))
            (ask: readString(q, 'ask'), answer: readString(q, 'answer')),
        ],
    ],
  );
}

/// A test while it is done: two right answers in a row make it harder, one
/// wrong answer makes it easier. The server checks the same rule.
class AdaptiveRun {
  AdaptiveRun(this.test, {Random? random})
    : level = test.level,
      _random = random ?? Random() {
    question = _pick();
  }

  final AdaptiveTest test;
  final Random _random;
  int level;
  int _row = 0;
  late AdaptiveQuestion question;
  final answers = <({int level, String ask, bool correct})>[];
  final _used = <String>{};

  /// Questions behind the child, for "3 of 8".
  int get passed => answers.length;

  bool get finished => answers.length == test.questions;

  void answer({required bool correct}) {
    answers.add((level: level, ask: question.ask, correct: correct));
    if (!correct) {
      _row = 0;
      if (level > 1) level--;
    } else if (++_row == 2) {
      _row = 0;
      if (level < test.levels) level++;
    }
    if (!finished) question = _pick();
  }

  AdaptiveQuestion _pick() {
    if (test.skill == AdaptiveSkill.memory) {
      // No digit follows itself, so a repeated one is never misheard.
      final digits = <int>[];
      while (digits.length < test.firstDigits + level - 1) {
        final next = 1 + _random.nextInt(9);
        if (digits.isEmpty || digits.last != next) digits.add(next);
      }
      return (ask: digits.join(' '), answer: digits.join());
    }
    final left = [
      for (final q in test.bank[level - 1])
        if (!_used.contains(q.ask)) q,
    ];
    final chosen = left[_random.nextInt(left.length)];
    _used.add(chosen.ask);
    return chosen;
  }
}

/// Practice with help, at the child's level. A question that was not right
/// comes back at the end, at most [tries] times in all, so it stays kind.
class TrainingRun extends AdaptiveRun {
  TrainingRun(super.test, {super.random}) {
    _queue.add((question, 1));
    while (_queue.length < test.questions) {
      final next = _pick();
      // Number memory makes its own questions, which can come out the same.
      if (_queue.every((q) => q.$1.ask != next.ask)) _queue.add((next, 1));
    }
  }

  static const tries = 3;

  final _queue = <(AdaptiveQuestion, int)>[];

  @override
  int get passed => test.questions - _queue.length;

  @override
  bool get finished => _queue.isEmpty;

  /// [answers] keeps the first try of each question only.
  @override
  void answer({required bool correct}) {
    final (asked, tried) = _queue.removeAt(0);
    if (tried == 1) {
      answers.add((level: level, ask: asked.ask, correct: correct));
    }
    if (!correct && tried < tries) _queue.add((asked, tried + 1));
    if (!finished) question = _queue.first.$1;
  }
}
