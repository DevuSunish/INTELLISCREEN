import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/assessment_activity.dart';
import 'package:frontend/models/assessment_content.dart';
import 'package:frontend/screens/module_intro_screen.dart';

const content = AssessmentContent(
  ageGroup: '8-10',
  session: 'S01',
  handwritingIntro: 'Intro',
  copy: TimedTask(id: 'c', script: 'Copy this.', text: 't'),
  dictation: TimedTask(id: 'd', script: 'Write this.', text: 't'),
  reading: ReadingContent(id: 'r', script: 'Read.', title: 't', passage: 'p'),
  phonological: [],
  ran: RanContent(id: 'n', script: 's', goScript: 'Go.', rows: []),
  memory: MemoryContent(condition: 'FORWARD', script: 's', levels: []),
);

void main() {
  testWidgets('title, then one rule at a time, then the questions', (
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
          home: ModuleIntroScreen(
            activity: activity,
            content: content,
            questions: (_) => const Scaffold(body: Text('QUESTIONS')),
          ),
        ),
      );
      expect(find.text(activity.title), findsOneWidget);
      expect(find.textContaining('Guide 1 of'), findsNothing);
      await tester.pump(ModuleIntroScreen.titleTime);
      await tester.pumpAndSettle();
      expect(find.textContaining('Guide 1 of'), findsOneWidget);
      while (find.text('Next').evaluate().isNotEmpty) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Show Questions'));
      await tester.pumpAndSettle();
      expect(find.text('QUESTIONS'), findsOneWidget);
    }
  });
}
