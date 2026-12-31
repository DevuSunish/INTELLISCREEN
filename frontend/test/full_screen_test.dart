import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/assessment_content.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/screens/assessment_modules.dart';
import 'package:frontend/state/assessment_controller.dart';
import 'package:frontend/theme/app_theme.dart';

/// Always allows timing and only remembers what was saved.
class _Controller extends AssessmentController {
  _Controller()
    : super(
        child: const ChildRecord(
          backendId: 1,
          participantCode: 'P-1',
          name: 'P-1',
          grade: 'g',
          gender: 'x',
        ),
      );

  final saved = <String, int?>{};

  @override
  bool canRecord(String activityKey) => true;

  @override
  Future<void> saveResponse(
    String itemId, {
    String? response,
    ItemMark? mark,
    String? remarks,
    int? durationMs,
  }) async => saved[itemId] = durationMs;
}

void main() {
  final all = jsonDecode(
    File('test/session2.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  for (final size in const [Size(360, 640), Size(740, 340)]) {
    testWidgets('the task opens full screen with its timer at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final content = AssessmentContent.fromJson(
        all['14-15'] as Map<String, dynamic>,
      );
      final controller = _Controller();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: ModulePages(
            controller: controller,
            activity: ScreeningActivities.all.first,
            content: content,
          ),
        ),
      );
      await tester.tap(find.text('Show Question'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start'));
      await tester.pump(const Duration(milliseconds: 200));

      // Touching the text itself opens it; the timer goes on.
      await tester.tap(find.text(content.copy.text));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byTooltip('Minimize'), findsOneWidget);
      expect(find.text('Stop').hitTestable(), findsOneWidget);
      // The whole text is on the screen, and nothing scrolls.
      final large = find.text(content.copy.text).hitTestable();
      expect(find.byType(Scrollable).hitTestable(), findsNothing);
      final shown = tester.getRect(large);
      expect(shown.bottom, lessThanOrEqualTo(size.height));
      expect(shown.right, lessThanOrEqualTo(size.width));

      // Small again, still running, then large again and stopped.
      await tester.tap(find.byTooltip('Minimize'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Stop & Save'), findsOneWidget);
      expect(controller.saved, isEmpty);
      await tester.tap(find.text('Full screen').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      expect(controller.saved.keys, [content.copy.id]);
      // It stays open: go on, or try again.
      expect(find.text('Try Again').hitTestable(), findsOneWidget);
      expect(find.textContaining('Saved. Minimize'), findsOneWidget);
      await tester.tap(find.byTooltip('Minimize'));
      await tester.pumpAndSettle();
      expect(find.text('Try Again').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final ageGroup in all.keys) {
    for (final key in ['reading', 'ran']) {
      testWidgets('$key of ages $ageGroup opens full screen', (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: ModulePages(
              controller: _Controller(),
              activity: ScreeningActivities.all.firstWhere((a) => a.id == key),
              content: AssessmentContent.fromJson(
                all[ageGroup] as Map<String, dynamic>,
              ),
            ),
          ),
        );
        // Past the instructions.
        while (find.text('Show Questions').evaluate().isEmpty) {
          await tester.tap(find.text('Next'));
          await tester.pump();
        }
        await tester.tap(find.text('Show Questions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Full screen'));
        await tester.pumpAndSettle();
        expect(find.text('Start').hitTestable(), findsOneWidget);
        await tester.tap(find.byTooltip('Minimize'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Minimize'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
