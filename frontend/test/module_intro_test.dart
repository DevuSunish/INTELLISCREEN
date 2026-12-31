import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/assessment_content.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/screens/assessment_modules.dart';
import 'package:frontend/state/assessment_controller.dart';
import 'package:frontend/theme/app_theme.dart';

const content = AssessmentContent(
  ageGroup: '8-10',
  session: 'S01',
  handwritingIntro: 'Intro',
  copy: TimedTask(id: 'c', script: 'Copy this.', text: 't'),
  dictation: TimedTask(id: 'd', script: 'Write this.', text: 't'),
  reading: ReadingContent(id: 'r', script: 'Read.', title: 't', passage: 'p'),
  phonological: [
    PhonologicalSection(
      title: 'Sounds',
      items: [
        PhonologicalItem(
          id: 'p1',
          number: 1,
          isMultipleChoice: false,
          question: 'Q',
          options: [],
        ),
      ],
    ),
  ],
  ran: RanContent(id: 'n', script: 's', goScript: 'Go.', rows: []),
  memory: MemoryContent(
    condition: 'FORWARD',
    script: 's',
    levels: [
      MemoryLevel(
        label: 'Level 1',
        trials: [
          [1, 2],
        ],
      ),
    ],
  ),
);

void main() {
  testWidgets('one rule at a time, then the questions, and back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2376);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final activity in ScreeningActivities.all.where(
      (a) => a.id != 'handwriting',
    )) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(activity.id),
          theme: buildAppTheme(),
          home: ModulePages(
            controller: AssessmentController(
              child: const ChildRecord(
                backendId: 1,
                participantCode: 'P-1',
                name: 'P-1',
                grade: 'g',
                gender: 'x',
              ),
            ),
            activity: activity,
            content: content,
          ),
        ),
      );
      expect(find.textContaining('Step 1 of'), findsOneWidget);
      expect(find.textContaining('This activity records'), findsOneWidget);
      expect(find.text('Back'), findsNothing);
      while (find.text('Next').evaluate().isNotEmpty) {
        await tester.tap(find.text('Next'));
        await tester.pump();
        expect(find.textContaining('This activity records'), findsNothing);
      }
      await tester.tap(find.text('Show Questions'));
      await tester.pump();
      expect(find.text('Show Questions'), findsNothing);
      await tester.tap(find.text('Back'));
      await tester.pump();
      expect(find.text('Show Questions'), findsOneWidget);
    }
  });
}
