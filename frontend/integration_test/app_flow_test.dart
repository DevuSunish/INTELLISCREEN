// The whole app against a running server: a new parent account, a child, then
// Session 1 and Session 2 from start to finish, the comparison and the answers.
//
//   flutter test integration_test/app_flow_test.dart -d <device> \
//     --dart-define=INTELLISCREEN_API_URL=http://127.0.0.1:8000/api/v1 \
//     --dart-define=E2E_EMAIL=e2e-1@example.com
//
// It creates an account and a child on that server, so use a test server, and
// a new email each time. On a phone it replaces the installed app and removes
// it afterwards, with the children's names kept on that phone: use a spare one.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/screens/splash_screen.dart';
import 'package:frontend/services/api_client.dart';
import 'package:integration_test/integration_test.dart';

const email = String.fromEnvironment('E2E_EMAIL');
const password = 'e2ePassword123';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('two sessions from sign-up to report', (tester) async {
    expect(email, isNotEmpty, reason: 'pass --dart-define=E2E_EMAIL=...');
    await runFlow(tester, email);
  });
}

/// Pumps for a moment. Not pumpAndSettle: the mascot never stops moving.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  // Up to 30 s: a remote database (Neon) can take several seconds per request.
  for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await waitFor(tester, finder);
  // A message at the bottom may cover the button for a few seconds.
  for (var i = 0; i < 80 && find.byType(SnackBar).evaluate().isNotEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.ensureVisible(finder.first);
  await settle(tester);
  await tester.tap(finder.first);
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) => tap(
  tester,
  find.text(text).hitTestable().evaluate().isEmpty
      ? find.text(text)
      : find.text(text).hitTestable(),
);

Future<void> runFlow(WidgetTester tester, String email) async {
  await tester.pumpWidget(const MyApp());
  await tester.pump(SplashScreen.duration);
  await settle(tester);
  // A new device shows the introduction first.
  if (find.text('Skip').evaluate().isNotEmpty) await tapText(tester, 'Skip');

  // A parent account.
  await tapText(tester, 'New here? Create an account');
  await waitFor(tester, find.text('Your details'));
  await tapText(tester, 'Parent');
  Future<void> type(String label, String text) async {
    final field = find.widgetWithText(TextFormField, label);
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await settle(tester);
  }

  await type('Full Name *', 'E2E Parent');
  await type('Email Address *', email);
  await type('Password *', password);
  await type('Confirm Password *', password);
  await tap(tester, find.widgetWithText(ElevatedButton, 'Create Account'));

  // A child of 8, with consent to audio but not to photos.
  await tapText(tester, 'Add child');
  await waitFor(tester, find.text('Child Name *'));
  await tester.enterText(find.byType(TextFormField).first, 'Test Child');
  await settle(tester);
  await tap(tester, find.byType(TextFormField).at(1));
  await tapText(tester, 'OK');
  await tap(tester, find.byType(DropdownButtonFormField<String>));
  await tapText(tester, 'Grade 3');
  await tapText(tester, 'The parent/guardian consents to audio recording');
  await tapText(tester, 'Save Profile');
  await waitFor(tester, find.text('Test Child'));

  for (final session in ['Session 1', 'Session 2']) {
    await tapText(tester, 'New Assessment');
    await waitFor(tester, find.text('Choose the session'));
    // Session 2 is suggested once Session 1 is finished.
    final chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, session),
    );
    expect(chip.selected, isTrue, reason: '$session is suggested');
    await tapText(tester, 'Start Assessment');
    await waitFor(tester, find.textContaining('$session •'));
    await _runSession(tester);
    await tapText(tester, 'Complete & Save Screening Session');
    await tapText(tester, 'Finish');
    await waitFor(tester, find.text('New Assessment'));
  }

  await checkProgress(tester);
}

/// Both sessions are in Progress and their answers can be read. Then signs out.
Future<void> checkProgress(WidgetTester tester) async {
  await tapText(tester, 'Progress');
  await waitFor(tester, find.text('2 completed'));
  await waitFor(tester, find.textContaining('Session 2 • Ages'));
  await waitFor(tester, find.textContaining('Session 1 • Ages'));
  final answers = find.text('Tap to see answers and report');
  for (var i = 0; i < 20 && answers.evaluate().isEmpty; i++) {
    await tester.drag(
      find.byType(RefreshIndicator).hitTestable(),
      const Offset(0, -300),
    );
    await settle(tester);
  }
  await tapText(tester, 'Tap to see answers and report');
  await waitFor(tester, find.textContaining('Audio: saved'));
  expect(find.textContaining('not marked'), findsNothing);
  await tap(tester, find.byType(BackButton));

  await tapText(tester, 'Profile');
  await tapText(tester, 'Sign Out');
  await tapText(tester, 'Yes, sign out');
  await waitFor(tester, find.text('New here? Create an account'));
  expect(AuthSession.instance.isAuthenticated, isFalse);
}

Future<void> _runSession(WidgetTester tester) async {
  Future<void> leaveModule() async {
    await tapText(tester, 'Mark Module Completed');
    await waitFor(tester, find.text('Well done!'));
    final more = find.text('All modules').evaluate().isNotEmpty;
    await tapText(tester, more ? 'All modules' : 'Finish the assessment');
  }

  /// Past the guide of the next module.
  Future<void> openNext() async {
    await tapText(tester, 'Start activity');
    await waitFor(tester, find.textContaining('Step 1 of'));
    await settle(tester);
    while (find.text('Show Questions').evaluate().isEmpty) {
      await tapText(tester, 'Next');
    }
    await tapText(tester, 'Show Questions');
  }

  /// Taps Next of the one-at-a-time steps. False on the last step.
  Future<bool> nextStep() async {
    final next = find.text('Next').hitTestable();
    if (next.evaluate().isEmpty) return false;
    await tap(tester, next);
    return true;
  }

  Future<void> record(String start) async {
    await tapText(tester, start);
    await tester.pump(const Duration(seconds: 1));
    await tapText(tester, 'Stop & Save');
    await waitFor(tester, find.textContaining('Saved recording:'));
  }

  // Handwriting: two timed tasks, without photos.
  await tapText(tester, 'Start activity');
  for (var task = 0; task < 2; task++) {
    await tapText(tester, 'Show Question');
    await tapText(tester, 'Start');
    await tapText(tester, 'Stop & Save');
    await waitFor(tester, find.textContaining('Saved time:').hitTestable());
    await tapText(tester, 'Next');
    await waitFor(tester, find.textContaining('has not consented'));
    await tapText(tester, task == 0 ? 'Next Task' : 'Mark Module Completed');
  }
  await waitFor(tester, find.text('Well done!'));
  await tapText(tester, 'All modules');
  await waitFor(tester, find.text('1 of 5 modules'));

  await openNext();
  await record('Start Recording');
  await tapText(tester, 'Next'); // to the page with the words
  await leaveModule();

  // Sounds: the first option, or Correct where there are none.
  await openNext();
  do {
    final option = find.textContaining('A: ').hitTestable();
    final open = find.text('Correct').hitTestable();
    if (option.evaluate().isEmpty && open.evaluate().isEmpty) {
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -250),
      );
      await settle(tester);
    }
    await tap(tester, option.evaluate().isNotEmpty ? option : open);
  } while (await nextStep());
  await waitFor(tester, find.textContaining('All answers saved'));
  await leaveModule();

  await openNext();
  await record('Start Recording');
  await leaveModule();

  // Memory: every answer is typed.
  await openNext();
  do {
    final fields = find.byType(TextField);
    for (var i = 0; i < fields.evaluate().length; i++) {
      await tester.ensureVisible(fields.at(i));
      await tester.enterText(fields.at(i), '482');
      await settle(tester);
    }
  } while (await nextStep());
  await waitFor(tester, find.textContaining('All entries saved'));
  await leaveModule();
  await waitFor(tester, find.text('5 of 5 modules'));
}
