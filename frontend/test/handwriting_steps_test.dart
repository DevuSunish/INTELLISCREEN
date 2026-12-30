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
    await next('Next Task');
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

  testWidgets('long text for older children keeps its size and scrolls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final long = '${'She waited near the station for her brother. ' * 7}End.';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: HandwritingPages(
          controller: AssessmentController(
            child: const ChildRecord(
              backendId: 1,
              participantCode: 'P-1',
              name: 'P-1',
              grade: 'g',
              gender: 'x',
            ),
          ),
          content: AssessmentContent(
            ageGroup: '14-15',
            session: 'S01',
            handwritingIntro: 'Intro',
            copy: TimedTask(id: 'c', script: 'Copy this.', text: long),
            dictation: content.dictation,
            reading: content.reading,
            phonological: const [],
            ran: content.ran,
            memory: content.memory,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Show Question'));
    await tester.pumpAndSettle();
    final text = find.text(long);
    // Painted size over laid-out size: 1 means that nothing shrinks it.
    final box = tester.renderObject<RenderBox>(text);
    expect(tester.getRect(text).width / box.size.width, 1);
    expect(tester.widget<Text>(text).style!.fontSize, 22);
    final before = tester.getTopLeft(text).dy;
    await tester.dragFrom(
      tester.getTopLeft(text) + const Offset(40, 100),
      const Offset(0, -150),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(text).dy, lessThan(before));
    expect(find.text('Start').hitTestable(), findsOneWidget);
  });
}
