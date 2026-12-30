// End-to-end UI flow against a running backend. Run it twice, as separate app
// processes, with the same account:
//
//   flutter test integration_test/app_flow_test.dart -d linux \
//     --dart-define=INTELLISCREEN_API_URL=http://127.0.0.1:8000/api/v1 \
//     --dart-define=E2E_EMAIL=e2e-user@example.com --dart-define=E2E_PHASE=assess
//
// then again with E2E_PHASE=verify to check the saved data after a restart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/screens/splash_screen.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/api_client.dart';
import 'package:integration_test/integration_test.dart';

const email = String.fromEnvironment('E2E_EMAIL');
const phase = String.fromEnvironment('E2E_PHASE', defaultValue: 'assess');
const password = 'e2ePassword123';

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text).first;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Taps the app bar's back button (the app uses custom leading buttons).
Future<void> goBack(WidgetTester tester) async {
  await tester.tap(
    find
        .descendant(of: find.byType(AppBar), matching: find.byType(IconButton))
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  // Up to 30 s: a remote database (Neon) can take several seconds per request.
  for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
}

Future<void> signIn(WidgetTester tester, {required bool register}) async {
  if (register) {
    await tapText(tester, 'New here? Create an account');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'E2E Assessor');
    await tester.enterText(fields.at(1), email);
    await tester.enterText(fields.at(3), password);
    await tester.enterText(fields.at(4), password);
    await tapText(tester, 'Assessor');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
  } else {
    await tester.enterText(find.byType(TextFormField).at(0), email);
    await tester.enterText(find.byType(TextFormField).at(1), password);
    await tapText(tester, 'Sign In');
  }
  await waitFor(tester, find.text('Screening Dashboard'));
  await waitFor(tester, find.text('Welcome back, E2E Assessor!'));
}

Future<void> openSam(WidgetTester tester) async {
  await tapText(tester, 'Children');
  await waitFor(tester, find.text('Sam T. (Demo Profile)'));
  for (final name in ['Leo M.', 'Maya S.', 'Zoe K.']) {
    expect(find.textContaining(name), findsOneWidget);
  }
  expect(find.textContaining('Backend Profiles'), findsNothing);
  expect(find.text('Add Child'), findsOneWidget);
  await tapText(tester, 'Sam T. (Demo Profile)');
  await waitFor(tester, find.text('Assessment History'));
}

/// Times one handwriting task with the start/stop timer.
Future<void> timeTask(WidgetTester tester, int index) async {
  final start = find.text('Start Timer').at(index);
  await tester.ensureVisible(start);
  await tester.pumpAndSettle();
  await tester.tap(start);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 600));
  await tapText(tester, 'Stop & Save');
  await waitFor(tester, find.textContaining('Saved time:').at(index));
}

Future<void> completeModule(WidgetTester tester) async {
  await tapText(tester, 'Mark Module Completed');
  await waitFor(tester, find.textContaining('saved as "Completed"'));
  await goBack(tester);
}

Future<void> skipModule(WidgetTester tester, String title) async {
  await tapText(tester, title);
  await tapText(tester, 'Skip Module');
  await tester.tap(
    find.text('Skip Module').last,
  ); // the dialog's confirm button
  await tester.pumpAndSettle();
  // Wait for the saved state itself; an earlier "saved as" message may still be visible.
  await waitFor(
    tester,
    find.text('This module was skipped. Resume it below to record data.'),
  );
  await waitFor(tester, find.text('Resume Module'));
  await goBack(tester);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('INTELLISCREEN flow ($phase)', (tester) async {
    expect(email, isNotEmpty, reason: 'pass --dart-define=E2E_EMAIL=...');
    await tester.pumpWidget(const MyApp());
    await tester.pump(SplashScreen.duration);
    await tester.pumpAndSettle();
    // A new device shows the introduction first.
    if (find.text('Skip').evaluate().isNotEmpty) await tapText(tester, 'Skip');

    if (phase == 'assess') {
      await signIn(tester, register: true);
      expect(AuthSession.instance.isAuthenticated, isTrue);
      await openSam(tester);
      expect(find.text('No assessments yet'), findsOneWidget);

      await tapText(tester, 'New Assessment');
      await waitFor(tester, find.text('Start Assessment'));
      await tapText(tester, 'Start Assessment');
      await tapText(tester, 'Ages 5–7');
      await waitFor(tester, find.text('In Progress'));

      // Handwriting: both tasks timed, then completed.
      await tapText(tester, 'Handwriting');
      expect(find.text('The little bird sat on a tree.'), findsOneWidget);
      await timeTask(tester, 0);
      await timeTask(tester, 1);
      await completeModule(tester);
      await waitFor(tester, find.textContaining('1 of 5 modules'));

      // Leave the workflow and reopen it: progress comes back from the backend.
      await goBack(tester);
      await waitFor(tester, find.text('Assessment in progress'));
      await tapText(tester, 'New Assessment');
      await waitFor(tester, find.textContaining('1 of 5 modules'));

      // Phonological: a multiple-choice answer is auto-marked; the rest not attempted.
      await tapText(tester, 'Phonological Awareness');
      await tapText(tester, 'B: Hat');
      await waitFor(tester, find.text('Auto-marked: Correct'));
      final notAttempted = find.text('Not attempted');
      for (var i = 1; i < notAttempted.evaluate().length; i++) {
        await tester.ensureVisible(notAttempted.at(i));
        await tester.pumpAndSettle();
        await tester.tap(notAttempted.at(i));
        await tester.pumpAndSettle();
        await waitFor(
          tester,
          find.textContaining('${i + 1} of 8 items marked'),
        );
      }
      await completeModule(tester);

      // Recorded modules use the real microphone (arecord).
      for (final (title, start) in [
        ('Reading', 'Start Recording'),
        ('Rapid Automatized Naming (RAN)', 'Start (Timer + Recording)'),
        ('Memory (Digit Recall – Forward)', 'Start Recording'),
      ]) {
        if (title.startsWith('Memory')) {
          // Skipping is reversible: skip, then resume and record.
          await skipModule(tester, title);
          await tapText(tester, title);
          await tapText(tester, 'Resume Module');
          await waitFor(tester, find.text(start));
        } else {
          await tapText(tester, title);
        }
        await tester.ensureVisible(find.text(start));
        await tester.pumpAndSettle();
        await tester.tap(find.text(start));
        await tester.pump(const Duration(seconds: 2));
        await tester.tap(find.text('Stop & Save'));
        await tester.pump();
        await waitFor(tester, find.textContaining('Saved recording:'));
        await completeModule(tester);
      }
      await waitFor(tester, find.textContaining('5 of 5 modules'));

      await tapText(tester, 'Complete & Save Screening Session');
      await waitFor(tester, find.textContaining('Screening Session #'));
      // The profile reloads its history from the backend after returning.
      await waitFor(
        tester,
        find.textContaining('No screening result has been generated'),
      );
      expect(find.text('Modules completed or skipped: 5 of 5'), findsOneWidget);

      await tapText(tester, 'View saved responses');
      await waitFor(tester, find.textContaining('"Hat" Correct'));
      expect(find.text('Completed'), findsWidgets);
      expect(find.textContaining('Audio: saved'), findsNWidgets(3));
      expect(find.textContaining('not recorded'), findsNothing);
      await goBack(tester);

      // Sign out clears the token.
      await goBack(tester);
      await goBack(tester);
      await tapText(tester, 'Profile');
      await tapText(tester, 'Sign Out');
      expect(find.text('New here? Create an account'), findsOneWidget);
      expect(AuthSession.instance.isAuthenticated, isFalse);
    } else {
      // A fresh app process: sign in again and find the saved assessment.
      expect(AuthSession.instance.isAuthenticated, isFalse);
      await signIn(tester, register: false);
      await waitFor(tester, find.text('1 Completed'));
      await openSam(tester);
      await waitFor(tester, find.textContaining('Screening Session #'));
      expect(find.text('Completed'), findsWidgets);
      expect(find.text('Modules completed or skipped: 5 of 5'), findsOneWidget);
      expect(find.textContaining('Last screening completed'), findsOneWidget);
    }
  });
}
