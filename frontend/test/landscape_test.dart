import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/models/user_role.dart';
import 'package:frontend/screens/activity_detail_screen.dart';
import 'package:frontend/screens/add_child_screen.dart';
import 'package:frontend/screens/assessment_workflow_screen.dart';
import 'package:frontend/screens/child_profile_screen.dart';
import 'package:frontend/screens/create_account_screen.dart';
import 'package:frontend/screens/onboarding_screen.dart';
import 'package:frontend/screens/splash_screen.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/state/assessment_controller.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:frontend/widgets/celebration.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const child = ChildRecord(
  backendId: 1,
  participantCode: 'P-1',
  name: 'Anu',
  age: 9,
  grade: 'Grade 4',
  gender: 'x',
  isDemoRecord: false,
  isOwner: true,
);

const upright = Size(720, 1560);
const sideways = Size(1560, 720);

/// Turning the phone must not overflow any screen or reset a running timer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(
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

  setUp(() {
    childrenStore.clear();
    FlutterSecureStorage.setMockInitialValues({});
    final documents = Directory.systemTemp.createTempSync('turn-').path;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => documents,
        );
    AuthSession.instance.signIn(
      't',
      const AuthUser(id: 1, email: 'a@b.co', role: 'parent'),
    );
    final content = jsonDecode(
      File('test/session1_8_10.json').readAsStringSync(),
    );
    ApiClient.shared = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        final Object? reply = path.endsWith('/content')
            ? content
            : path.endsWith('/assessments/')
            ? [
                {
                  'id': 11,
                  'child_id': 1,
                  'assessment_type': 'screening',
                  'status': 'in_progress',
                  'age_group': '8-10',
                  'session': 'S01',
                  'created_at': '2026-12-17T10:00:00Z',
                  'activities': <Object>[],
                },
              ]
            : path.contains('/progress/')
            ? {
                'child_id': 1,
                'participant_code': 'P-1',
                'total_assessments': 0,
                'completed_assessments': 0,
                'in_progress_assessments': 0,
                'results_available': 0,
                'assessment_history': <Object>[],
              }
            : <Object>[];
        return http.Response.bytes(
          utf8.encode(jsonEncode(reply)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull);
  }

  Future<void> show(WidgetTester tester, Widget home, double textScale) async {
    tester.view.physicalSize = upright;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: child!,
        ),
        home: home,
      ),
    );
    await settle(tester);
  }

  Future<void> turn(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await settle(tester);
  }

  /// Shows [builder] once the questions have loaded.
  Widget loaded(Widget Function(AssessmentController) builder) {
    final controller = AssessmentController(child: child)..load();
    return ListenableBuilder(
      listenable: controller,
      builder: (_, _) =>
          controller.content == null ? const SizedBox() : builder(controller),
    );
  }

  final screens = <String, Widget Function()>{
    'splash': () => const SplashScreen(next: Scaffold()),
    'introduction': () => const OnboardingScreen(next: Scaffold()),
    'sign-in': () => const WelcomeLoginScreen(),
    'celebration': () => const BigCelebrationScreen(saved: 'Saved for Anu.'),
    'create account': () => const CreateAccountScreen(),
    'dashboard': () =>
        const DashboardScreen(role: UserRole.parent, email: 'a@b.co'),
    'child': () => const ChildProfileScreen(child: child),
    'add child': () => const AddChildScreen(),
    'workflow': () => const AssessmentWorkflowScreen(child: child),
    for (final activity in ScreeningActivities.all)
      activity.id: () => loaded(
        (c) => ActivityDetailScreen(controller: c, activity: activity),
      ),
  };

  for (final MapEntry(key: name, value: build) in screens.entries) {
    testWidgets('$name fits when the phone is turned', (tester) async {
      for (final scale in [1.0, 1.3]) {
        await show(tester, build(), scale);
        await turn(tester, sideways);
        if (name == 'introduction') {
          for (var page = 0; page < 4; page++) {
            await tester.tap(find.byIcon(Icons.arrow_forward_rounded).last);
            await settle(tester);
          }
        }
        // Every page of a module, both ways up.
        if (ScreeningActivities.all.any((a) => a.id == name)) {
          while (find.text('Mark Module Completed').evaluate().isEmpty) {
            await tester.tap(
              find
                  .textContaining(RegExp(r'^(Next|Next Task|Show Questions?)$'))
                  .hitTestable(),
            );
            await settle(tester);
            await turn(tester, upright);
            await turn(tester, sideways);
          }
        }
        await turn(tester, upright);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      }
    });
  }

  testWidgets('turning the phone keeps a running dictation timer', (
    tester,
  ) async {
    await show(
      tester,
      loaded(
        (c) => ActivityDetailScreen(
          controller: c,
          activity: ScreeningActivities.all.first,
        ),
      ),
      1,
    );
    for (final button in [
      'Show Question',
      'Next',
      'Next Task',
      'Show Question',
      'Start',
    ]) {
      await tester.tap(find.text(button));
      await settle(tester);
    }
    expect(find.text('Stop & Save'), findsOneWidget);
    await turn(tester, sideways);
    expect(find.text('Stop & Save').hitTestable(), findsOneWidget);
    expect(find.textContaining('The boy helped'), findsOneWidget);
    await turn(tester, upright);
    expect(find.text('Stop & Save'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await turn(tester, sideways);
    expect(find.textContaining('has not consented'), findsOneWidget);
  });
}
