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
  copy: TimedTask(id: 'c', script: 'Copy this.', text: 'Copy sentence'),
  dictation: TimedTask(id: 'd', script: 'Write this.', text: 'Said sentence'),
  reading: ReadingContent(id: 'r', script: 's', title: 't', passage: 'p'),
  phonological: [],
  ran: RanContent(id: 'n', script: 's', goScript: 'g', rows: []),
  memory: MemoryContent(condition: 'FORWARD', script: 's', levels: []),
);

void main() {
  testWidgets('each handwriting task shows its instruction first', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2376);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final controller = AssessmentController(
      child: const ChildRecord(
        backendId: 1,
        participantCode: 'P-1',
        name: 'P-1',
        grade: 'g',
        gender: 'x',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: HandwritingPages(controller: controller, content: content),
      ),
    );
    Future<void> next(String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
    }

    expect(find.text('"Copy this."'), findsOneWidget);
    expect(find.text('Copy sentence'), findsNothing);
    await next('Show Question');
    expect(find.text('Copy sentence'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    await next('Next');
    expect(
      find.textContaining('before proceeding to the next task'),
      findsOneWidget,
    );
    expect(find.text('"Write this."'), findsNothing);
    await next('Continue without photo');
    expect(find.text('"Write this."'), findsOneWidget);
    expect(find.textContaining('Said sentence'), findsNothing);
    await next('Show Question');
    expect(find.textContaining('Said sentence'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    await next('Next');
    expect(find.text('No photo yet'), findsOneWidget);
    expect(find.text('Next'), findsNothing);
    expect(find.text('Mark Module Completed'), findsOneWidget);
  });
}
