import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/screens/assessment_modules.dart';
import 'package:frontend/state/assessment_controller.dart';
import 'package:frontend/theme/app_theme.dart';

/// The Session 2 questions as the server sends them, on a small phone.
void main() {
  final all = jsonDecode(
    File('test/session2.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  Future<void> show(WidgetTester tester, String ageGroup, String key) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () =>
          (FontLoader('Lexend')..addFont(
                Future.value(
                  ByteData.sublistView(
                    File('assets/fonts/Lexend.ttf').readAsBytesSync(),
                  ),
                ),
              ))
              .load(),
    );
    final controller = AssessmentController(
      child: const ChildRecord(
        backendId: 1,
        participantCode: 'P-1',
        name: 'Anu',
        grade: 'g',
        gender: 'x',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: 1.3,
          maxScaleFactor: 1.3,
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ModuleContent(
              controller: controller,
              activityKey: key,
              content: AssessmentContent.fromJson(
                all[ageGroup] as Map<String, dynamic>,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull, reason: '$ageGroup $key');
  }

  for (final ageGroup in all.keys) {
    testWidgets('Session 2 for ages $ageGroup fits', (tester) async {
      for (final key in ['reading', 'phonological', 'ran', 'memory']) {
        await show(tester, ageGroup, key);
      }
      // Backwards: the answer is shown next to what is read aloud.
      expect(find.textContaining('Correct answer:'), findsWidgets);
    });
  }

  testWidgets('letters are shown large and open items have no answer', (
    tester,
  ) async {
    await show(tester, '5-7', 'phonological');
    expect(tester.widget<Text>(find.text('M')).style!.fontSize, 88);
    await show(tester, '11-13', 'phonological');
    expect(find.textContaining('No fixed answer'), findsWidgets);
    expect(find.textContaining('Expected:'), findsNothing);
  });
}
