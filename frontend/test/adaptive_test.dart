// The Adaptive tab and a whole adaptive test, on a small phone.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/models/adaptive.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/models/user_role.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _shots = String.fromEnvironment('OUT');

AdaptiveTest _test(AdaptiveSkill skill, {int level = 1}) => AdaptiveTest(
  skill: skill,
  level: level,
  levels: 5,
  questions: 8,
  firstDigits: 2,
  bank: [
    for (var l = 1; l <= 5; l++)
      [for (var i = 0; i < 8; i++) (ask: 'word $l$i', answer: 'word $l$i')],
  ],
);

/// The list of the open tab.
Finder _page(WidgetTester tester) => find
    .descendant(
      of: find.byType(RefreshIndicator),
      matching: find.byType(Scrollable),
    )
    .hitTestable()
    .first;

void main() {
  test('two right make it harder, one wrong makes it easier', () {
    final run = AdaptiveRun(_test(AdaptiveSkill.reading), random: Random(1));
    final levels = <int>[];
    for (final right in [true, true, true, true, false, true, true, true]) {
      levels.add(run.level);
      expect(run.question.ask, startsWith('word ${run.level}'));
      run.answer(correct: right);
    }
    expect(levels, [1, 1, 2, 2, 3, 2, 2, 3]);
    expect(run.finished, isTrue);
    expect({for (final a in run.answers) a.ask}, hasLength(8));
  });

  test('training repeats what was not right, three tries at most', () {
    for (final skill in AdaptiveSkill.values) {
      final run = TrainingRun(_test(skill, level: 2), random: Random(1));
      final first = run.question.ask;
      final asked = <String>[];
      while (!run.finished) {
        asked.add(run.question.ask);
        // The first one is never right; the third is right the second time.
        run.answer(
          correct:
              run.question.ask != first &&
              !(asked.length == 3 || asked.length > 30),
        );
      }
      expect(asked.where((a) => a == first), hasLength(3));
      expect(asked, hasLength(8 + 2 + 1));
      expect(run.passed, 8);
      expect(run.answers, hasLength(8));
      expect(run.answers.where((a) => a.correct), hasLength(6));
      expect({for (final a in run.answers) a.level}, {2});
    }
  });

  test('numbers get one digit longer with each level', () {
    for (var level = 1; level <= 5; level++) {
      final run = AdaptiveRun(_test(AdaptiveSkill.memory, level: level));
      expect(run.question.answer, matches('^[1-9]{${level + 1}}\$'));
      expect(run.question.ask.replaceAll(' ', ''), run.question.answer);
    }
  });

  late int count;
  late bool saveFails;
  Map<String, dynamic>? saved;
  Map<String, dynamic>? trained;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    childrenStore.clear();
    adaptiveReady = true;
    addTearDown(() => adaptiveReady = false);
    saved = null;
    trained = null;
    saveFails = false;
    AuthSession.instance.signIn(
      't',
      const AuthUser(id: 1, email: 'a@b.co', role: 'parent'),
    );
    ApiClient.shared = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        Object reply = <Object>[];
        Map<String, Object> result(String skill, int from, int to, int right) =>
            {
              'skill': skill,
              'start_level': from,
              'end_level': to,
              'correct': right,
              'questions': 8,
              'created_at': '2026-12-29T10:00:00Z',
            };
        if (path.endsWith('/children/')) {
          reply = [
            for (var id = 1; id <= count; id++)
              {
                'id': id,
                'participant_code': 'P-$id',
                'age_years': 9,
                'grade': 'Grade 4',
                'is_demo': false,
                'is_owner': true,
              },
          ];
        } else if (path.contains('/progress/')) {
          reply = {
            'child_id': int.parse(request.url.pathSegments.last),
            'participant_code': 'P',
            'total_assessments': 0,
            'completed_assessments': 0,
            'in_progress_assessments': 0,
            'results_available': 0,
            'assessment_history': <Object>[],
          };
        } else if (path.endsWith('/adaptive')) {
          reply = [
            for (var id = 1; id <= count; id++)
              {
                'child_id': id,
                'screened': id != 2,
                'open': [
                  if (id == 1) ...[
                    if (saved == null) 'sounds',
                    'memory',
                    'reading',
                  ],
                ],
                'done': [
                  if (id == 1) ...[
                    result('spelling', 1, 2, 5),
                    result('spelling', 2, 4, 7),
                    if (saved != null) result('sounds', 1, 5, 8),
                  ],
                ],
                'trained': [
                  if (id == 1 && trained != null) result('spelling', 4, 4, 7),
                ],
              },
          ];
        } else if (path.endsWith('/training')) {
          trained = jsonDecode(request.body) as Map<String, dynamic>;
          reply = result('spelling', 4, 4, 7);
        } else if (request.method == 'POST') {
          if (saveFails) return http.Response('{"detail":"Try later"}', 503);
          saved = jsonDecode(request.body) as Map<String, dynamic>;
          reply = result('sounds', 1, 5, 8);
        } else if (path.contains('/adaptive/1/')) {
          reply = {
            'skill': request.url.pathSegments.last,
            'level': request.url.query == 'training=1' ? 4 : 1,
            'levels': 5,
            'questions': 8,
            'first_digits': 2,
            'bank': [
              for (var l = 1; l <= 5; l++)
                [
                  for (var i = 0; i < 8; i++)
                    {
                      'ask': 'Say "snail$l$i" without the first sound.',
                      'answer': 'nail',
                    },
                ],
            ],
          };
        }
        return http.Response(jsonEncode(reply), 200);
      }),
    );
  });

  Future<void> shot(String name) async {
    if (_shots.isEmpty) return;
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_shots/$name.png'),
    );
  }

  Future<void> open(WidgetTester tester, UserRole role) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      for (final (family, file) in [
        ('Lexend', 'Lexend'),
        if (_shots.isNotEmpty) ('TitanOne', 'TitanOne-Regular'),
      ]) {
        final font = File('assets/fonts/$file.ttf');
        if (!font.existsSync()) continue;
        await (FontLoader(family)..addFont(
              Future.value(ByteData.sublistView(font.readAsBytesSync())),
            ))
            .load();
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: DashboardScreen(role: role, email: 'a@b.co'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adaptive'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('a new test is done, saved and shown as a level', (tester) async {
    count = 1;
    await open(tester, UserRole.parent);
    expect(find.text('3'), findsOneWidget); // the number on the tab
    expect(find.text('New tests'), findsOneWidget);
    await shot('a1');
    await tester.tap(find.text('Word sounds'));
    await tester.pumpAndSettle();
    await shot('a2');
    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await shot('a3');
    expect(find.text('Answer: nail'), findsOneWidget);

    // Leaving halfway asks first.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue the test'));
    await tester.pumpAndSettle();

    // Without a connection the answers stay, and saving can be repeated.
    saveFails = true;
    for (var i = 1; i <= 8; i++) {
      expect(find.text('Question $i of 8'), findsOneWidget);
      await tester.tap(find.text('Right'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Could not save the test'), findsOneWidget);
    saveFails = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('From level 1 to level 5'), findsOneWidget);
    await shot('a4');
    expect(
      [for (final a in saved!['answers'] as List) (a as Map)['level']],
      [1, 1, 2, 2, 3, 3, 4, 4],
    );
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Level 5 of 5', skipOffstage: false), findsWidgets);
    // The levels are in Progress.
    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Word sounds'),
      200,
      scrollable: _page(tester),
    );
    expect(find.text('Tests and training'), findsOneWidget);
    expect(find.text('Level 5 of 5'), findsOneWidget);
    await shot('a5');
    expect(tester.takeException(), isNull);
  });

  testWidgets('training helps, repeats, and shows in Progress', (tester) async {
    count = 1;
    await open(tester, UserRole.parent);
    await tester.scrollUntilVisible(
      find.text('Train: Spelling'),
      200,
      scrollable: _page(tester),
    );
    await tester.pumpAndSettle();
    await shot('b1');
    await tester.tap(find.text('Train: Spelling'));
    await tester.pumpAndSettle();
    await shot('b2');
    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await shot('b3');
    await tester.tap(find.text('Not yet'));
    await tester.pumpAndSettle();
    expect(find.text('Practise together'), findsOneWidget);
    await shot('b4');
    await tester.ensureVisible(find.text('Go on'));
    await tester.tap(find.text('Go on'));
    await tester.pumpAndSettle();
    // The other seven, then the first again.
    for (var i = 1; i <= 8; i++) {
      expect(find.text('Question $i of 8'), findsOneWidget);
      await tester.tap(find.text('Right'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('7 of 8 right at the first try'), findsOneWidget);
    await shot('b5');
    expect(trained!.containsKey('start_level'), isFalse);
    final answers = (trained!['answers'] as List).cast<Map>();
    expect({for (final a in answers) a['level']}, {4});
    expect(
      [for (final a in answers) a['correct']],
      [false, ...List.filled(7, true)],
    );
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    await shot('b6');
    await tester.scrollUntilVisible(
      find.textContaining('Trained 1 time,'),
      200,
      scrollable: _page(tester),
    );
    await tester.pumpAndSettle();
    await shot('b7');
    expect(tester.takeException(), isNull);
  });

  testWidgets('number memory checks what is typed', (tester) async {
    count = 1;
    await open(tester, UserRole.parent);
    await tester.tap(find.text('Number memory'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    for (var i = 1; i <= 2; i++) {
      final asked = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .firstWhere((t) => RegExp(r'^\d( \d)+$').hasMatch(t));
      expect(asked, hasLength(3));
      await tester.enterText(find.byType(TextField), asked.replaceAll(' ', ''));
      await tester.pump();
      if (i == 1) await shot('a6');
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    // Two right: three digits now.
    expect(find.textContaining(RegExp(r'^\d \d \d$')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('many children are a list, new tests first', (tester) async {
    count = 12;
    await open(tester, UserRole.assessor);
    expect(find.text('3 new'), findsOneWidget);
    expect(find.text('Training only, no screening yet'), findsOneWidget);
    await shot('a7');
    await tester.tap(find.text('3 new'));
    await tester.pumpAndSettle();
    expect(find.text('New tests'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('while it is off, no tests are shown anywhere', (tester) async {
    adaptiveReady = false;
    count = 1;
    await open(tester, UserRole.parent);
    expect(find.textContaining('Coming soon'), findsOneWidget);
    expect(find.text('New tests'), findsNothing);
    expect(find.textContaining('Train:'), findsNothing);
    expect(find.text('3'), findsNothing); // no number on the tab
    await shot('c1');
    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    expect(find.text('Tests and training'), findsNothing);
    expect(find.text('Previous reports'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('before a screening it says what to do', (tester) async {
    count = 2;
    await open(tester, UserRole.parent);
    await tester.tap(find.widgetWithText(ChoiceChip, 'P-2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('finished a screening'), findsOneWidget);
    // Training needs no screening.
    expect(find.text('Train: Number memory'), findsOneWidget);
  });
}
