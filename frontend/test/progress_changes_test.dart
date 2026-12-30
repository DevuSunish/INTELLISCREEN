import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/models/screening_changes.dart';
import 'package:frontend/services/report_pdf.dart';
import 'package:frontend/widgets/mascot.dart';

const _done = {
  'handwriting': ActivityStatus.completed,
  'reading': ActivityStatus.completed,
  'phonological': ActivityStatus.completed,
  'ran': ActivityStatus.completed,
  'memory': ActivityStatus.completed,
};

AssessmentSummary _assessment(
  int id, {
  String session = 'S01',
  AssessmentStatus status = AssessmentStatus.completed,
  Map<String, ActivityStatus> activities = _done,
}) => AssessmentSummary(
  id: id,
  assessmentType: 'screening',
  status: status,
  ageGroup: '5-7',
  session: session,
  createdAt: DateTime(2026, 12, id),
  activityStatuses: activities,
);

ScreeningData _data(
  AssessmentSummary a, {
  int naming = 30000,
  int correct = 5,
  String longest = '4731',
}) => ScreeningData(a, [
  SavedResponse(itemId: 'RAN_x', activityKey: 'ran', durationMs: naming),
  for (var i = 0; i < 8; i++)
    SavedResponse(
      itemId: 'PA_$i',
      activityKey: 'phonological',
      mark: i < correct ? ItemMark.correct : ItemMark.incorrect,
    ),
  SavedResponse(
    itemId: 'MEM_1',
    activityKey: 'memory',
    mark: ItemMark.correct,
    response: longest,
  ),
  const SavedResponse(
    itemId: 'MEM_2',
    activityKey: 'memory',
    mark: ItemMark.incorrect,
    response: '123456789',
  ),
], const []);

void main() {
  test('only finished screenings of one kind are compared', () {
    final series = screeningSeries([
      _data(_assessment(9), naming: 26500, correct: 6, longest: '47'),
      _data(_assessment(8, session: 'S02')),
      _data(_assessment(5)),
    ]);
    expect(series.map((s) => s.title), [
      'Session 1 • Ages 5–7',
      'Session 2 • Ages 5–7',
    ]);
    expect(series.first.dates.map((d) => d.day), [5, 9]);
    Measure of(String word) =>
        series.first.measures.singleWhere((m) => m.title.contains(word));
    expect(of('Naming').change, contains('faster'));
    expect(of('Sound').values, [5, 6]);
    expect(of('Sound').change, '1 correct more');
    expect(of('Longest').values, [4, 2]);
    expect(of('Longest').change, '2 digits fewer');
    // Nothing recorded, so not shown.
    expect(series.first.measures.where((m) => m.title.contains('Reading')), []);
    expect(series.last.measures.first.change, isNull);
  });

  test('a skipped module is not compared', () {
    final skipped = _assessment(
      9,
      activities: {..._done, 'ran': ActivityStatus.skipped},
    );
    final series = screeningSeries([_data(skipped), _data(_assessment(5))]);
    final naming = series.single.measures.singleWhere(
      (m) => m.title.contains('Naming'),
    );
    expect(naming.values, [30000, null]);
    expect(naming.change, isNull);
  });

  test('Session 2 follows a finished Session 1', () {
    ChildProgress progress(List<AssessmentSummary> history) => ChildProgress(
      childId: 1,
      participantCode: 'P',
      totalAssessments: 0,
      completedAssessments: 0,
      inProgressAssessments: 0,
      resultsAvailable: 0,
      history: history,
    );
    expect(progress([]).nextSession('5-7'), 'S01');
    expect(progress([_assessment(3)]).nextSession('5-7'), 'S02');
    expect(progress([_assessment(3)]).nextSession('8-10'), 'S01');
    expect(
      progress([_assessment(4, session: 'S02'), _assessment(3)])
          .nextSession('5-7'),
      'S01',
    );
    final many = progress([
      _assessment(9, status: AssessmentStatus.cancelled),
      for (var id = 8; id > 1; id--) _assessment(id),
    ]);
    expect(comparableScreenings(many).map((a) => a.id), [8, 7, 6, 5]);
  });

  testWidgets('the PDF report holds the comparison', (tester) async {
    final history = [_assessment(9), _assessment(5)];
    final data = [for (final a in history) _data(a)];
    final bytes = await tester.runAsync(
      () => buildScreeningReport(
        const ChildRecord(
          backendId: 1,
          participantCode: 'P-1',
          name: 'Anu',
          age: 6,
          grade: 'Grade 1',
          gender: 'x',
          isDemoRecord: false,
        ),
        ChildProgress(
          childId: 1,
          participantCode: 'P-1',
          totalAssessments: 2,
          completedAssessments: 2,
          inProgressAssessments: 0,
          resultsAvailable: 0,
          history: history,
        ),
        responses: {for (final d in data) d.assessment.id: d.responses},
        series: screeningSeries(data),
      ),
    );
    expect(latin1.decode(bytes!.take(4).toList()), '%PDF');
    File('build/sample_progress.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
  });

  testWidgets('the mascot looks around, and is still when asked', (
    tester,
  ) async {
    Future<bool> moves({required bool still}) async {
      await tester.pumpWidget(
        MediaQuery(
          key: ValueKey(still),
          data: MediaQueryData(disableAnimations: still),
          child: const Center(child: Mascot()),
        ),
      );
      CustomPainter? painter() => tester
          .widget<CustomPaint>(
            find.descendant(
              of: find.byType(Mascot),
              matching: find.byType(CustomPaint),
            ),
          )
          .painter;
      final before = painter()!;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 400));
      return painter()!.shouldRepaint(before);
    }

    expect(await moves(still: false), isTrue);
    expect(await moves(still: true), isFalse);
  });
}
