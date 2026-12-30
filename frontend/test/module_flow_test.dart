import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/assessment_activity.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/screens/assessment_workflow_screen.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// From the module card to its questions, on the real screens.
void main() {
  var started = true;
  // When set, the questions arrive only once this completes.
  Completer<void>? slowContent;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    started = true;
    slowContent = null;
    FlutterSecureStorage.setMockInitialValues({});
    final documents = Directory.systemTemp.createTempSync('flow-test-').path;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => documents,
        );
    AuthSession.instance.signIn(
      't',
      const AuthUser(id: 1, email: 'a@b.co', role: 'parent'),
    );
    final content = File('test/session1_8_10.json').readAsStringSync();
    final assessment = {
      'id': 11,
      'child_id': 1,
      'assessment_type': 'screening',
      'status': 'in_progress',
      'age_group': '8-10',
      'session': 'S01',
      'created_at': '2026-12-17T10:00:00Z',
      'activities': <Object>[],
    };
    ApiClient.shared = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/content')) await slowContent?.future;
        final Object body = path.endsWith('/content')
            ? jsonDecode(content) as Object
            : path.endsWith('/assessments/')
            ? request.method == 'POST'
                  ? assessment
                  : [if (started) assessment]
            : <Object>[];
        return http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// A piece of the first task on each module's questions page.
  final expected = {
    'handwriting': 'Step 1 of 4',
    'reading': 'Our school has a small garden',
    'phonological': 'Question 1 of 8',
    'ran': 'Start (Timer + Recording)',
    'memory': 'Level 1 of',
  };

  setUpAll(() async {
    final loader = FontLoader('Lexend')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/Lexend.ttf').readAsBytesSync(),
          ),
        ),
      );
    await loader.load();
  });

  for (final activity in ScreeningActivities.all) {
    testWidgets('${activity.id}: title, guide, then questions', (tester) async {
      tester.view.physicalSize = const Size(1080, 2376);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const AssessmentWorkflowScreen(
            child: ChildRecord(
              backendId: 1,
              participantCode: 'P-1',
              name: 'P-1',
              age: 9,
              grade: 'g',
              gender: 'x',
              isDemoRecord: false,
            ),
          ),
        ),
      );
      await settle(tester);
      final title = find.text(activity.title);
      await tester.scrollUntilVisible(title, 200);
      await tester.ensureVisible(title);
      await tester.tap(title);
      await settle(tester);
      if (activity.id != 'handwriting') {
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
      }
      while (activity.id != 'handwriting' &&
          find.text('Next').evaluate().isNotEmpty) {
        await tester.tap(find.text('Next'));
        await settle(tester);
      }
      if (activity.id != 'handwriting') {
        await tester.tap(find.text('Show Questions'));
        await settle(tester);
      }

      expect(tester.takeException(), isNull);
      expect(find.textContaining(expected[activity.id]!), findsOneWidget);
    });
  }

  testWidgets('Start on a module needs no separate Start Assessment', (
    tester,
  ) async {
    started = false;
    tester.view.physicalSize = const Size(1080, 2376);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const AssessmentWorkflowScreen(
          child: ChildRecord(
            backendId: 1,
            participantCode: 'P-1',
            name: 'P-1',
            age: 9,
            grade: 'g',
            gender: 'x',
            isDemoRecord: false,
          ),
        ),
      ),
    );
    await settle(tester);
    final title = find.text('Handwriting');
    await tester.scrollUntilVisible(title, 200);
    await tester.ensureVisible(title);
    await tester.tap(title);
    await settle(tester);
    expect(find.text('Step 1 of 4'), findsOneWidget);
  });

  testWidgets('Start while the questions are loading shows no extra screen', (
    tester,
  ) async {
    slowContent = Completer<void>();
    tester.view.physicalSize = const Size(1080, 2376);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const AssessmentWorkflowScreen(
          child: ChildRecord(
            backendId: 1,
            participantCode: 'P-1',
            name: 'P-1',
            age: 9,
            grade: 'g',
            gender: 'x',
            isDemoRecord: false,
          ),
        ),
      ),
    );
    await settle(tester);
    final title = find.text('Handwriting');
    await tester.scrollUntilVisible(title, 200);
    await tester.ensureVisible(title);
    await tester.tap(title);
    await settle(tester);
    expect(
      find.textContaining('Start the assessment and choose'),
      findsNothing,
    );
    slowContent!.complete();
    await settle(tester);
    expect(find.text('Step 1 of 4'), findsOneWidget);
  });
}
