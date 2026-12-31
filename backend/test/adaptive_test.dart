import 'dart:convert';

import 'package:intelliscreen_backend/src/core/adaptive_content.dart';
import 'package:intelliscreen_backend/src/core/content.dart';
import 'package:test/test.dart';

import 'test_helpers.dart';

/// Answers that follow the rule from [start], right where [right] says so.
List<Map<String, Object>> _answers(int start, List<bool> right) {
  final given = <(int, bool)>[];
  for (final correct in right) {
    given.add((adaptiveEndLevel(start, given)!, correct));
  }
  return [
    for (final (level, correct) in given)
      {'level': level, 'ask': 'x', 'correct': correct},
  ];
}

void main() {
  group('the rule', () {
    test('two right go up, one wrong goes down, within the levels', () {
      const yes = true, no = false;
      for (final (start, right, end) in [
        (1, [yes, yes], 2),
        (1, [yes, no, yes], 1),
        (3, [no, no, no, no], 1),
        (4, [yes, yes, yes, yes, yes, yes], 5),
        (2, [yes, yes, no, yes, yes], 3),
      ]) {
        final answers = _answers(start, right);
        expect(
          adaptiveEndLevel(start, [
            for (final a in answers) (a['level'] as int, a['correct'] as bool),
          ]),
          end,
          reason: '$start $right',
        );
      }
      expect(adaptiveEndLevel(1, [(3, true)]), isNull);
    });
  });

  test('every level has enough different questions, none from the guide', () {
    final guide = [
      for (final age in ageGroups)
        for (final session in sessions)
          for (final item in phonologicalItems(age, session).values)
            '${item['question']}'.toLowerCase(),
    ];
    for (final skill in adaptiveSkills.skip(1)) {
      expect(adaptiveBank(skill, 2), adaptiveBank(skill));
      final bank = [...adaptiveBank(skill), ...adaptiveBank(skill, 1)];
      expect(bank, hasLength(adaptiveLevels * 2));
      final all = [
        for (final level in bank) ...[for (final q in level) q['ask']],
      ];
      expect(all.toSet(), hasLength(all.length), reason: skill);
      for (final level in bank) {
        expect(level, hasLength(adaptiveQuestions), reason: skill);
        for (final q in level) {
          expect(q['answer'], isNotEmpty);
          expect(guide, isNot(contains(q['ask']!.toLowerCase())));
        }
      }
    }
  });

  group('the server', () {
    late TestApp app;
    late Map<String, String> parent;
    late int childId;

    setUp(() async {
      app = TestApp();
      await app.init();
      parent = await authHeadersFor(app, email: 'parent@example.com');
      childId = (await readJsonBody(await app.send(
        'POST',
        '$apiPrefix/children/',
        jsonBody: {
          'participant_code': 'kid-1',
          'age_years': 6,
          'audio_consent': true,
          'photo_consent': true,
        },
        headers: parent,
      )))['id'] as int;
    });
    tearDown(() => app.dispose());

    Future<Map> mine([Map<String, String>? who]) async => (await readJsonList(
          await app.send('GET', '$apiPrefix/adaptive', headers: who ?? parent),
        ))
            .cast<Map>()
            .singleWhere((c) => c['child_id'] == childId);

    Future<int> save(String skill, int start, List<bool> right,
            [Map<String, String>? who]) async =>
        (await app.send(
          'POST',
          '$apiPrefix/adaptive/$childId',
          headers: who ?? parent,
          jsonBody: {
            'skill': skill,
            'start_level': start,
            'answers': _answers(start, right),
          },
        ))
            .statusCode;

    Future<int> startOf(String skill) async => (await readJsonBody(
          await app.send(
            'GET',
            '$apiPrefix/adaptive/$childId/$skill',
            headers: parent,
          ),
        ))['level'] as int;

    test('tests appear after a finished screening and adapt', () async {
      expect((await mine())['open'], isEmpty);
      expect((await mine())['screened'], isFalse);
      expect(
        (await app.send('GET', '$apiPrefix/adaptive/$childId/sounds',
                headers: parent))
            .statusCode,
        409,
      );
      await completeAssessment(app, parent, childId);
      expect((await mine())['open'], adaptiveSkills);

      final start = await startOf('reading');
      expect(start, 1);
      // All right: 1, 1, 2, 2, 3, 3, 4, 4, then 5 next time.
      expect(await save('reading', start, List.filled(8, true)), 201);
      final after = await mine();
      expect(after['open'], isNot(contains('reading')));
      final done = (after['done'] as List).single as Map;
      expect(
        (done['start_level'], done['end_level'], done['correct']),
        (1, 5, 8),
      );
      // Sent again: not saved twice.
      expect(await save('reading', start, List.filled(8, true)), 409);

      // A new screening brings the test back, at the level it ended on.
      await completeAssessment(app, parent, childId);
      expect((await mine())['open'], contains('reading'));
      expect(await startOf('reading'), 5);
    });

    test('training is always open and changes no test', () async {
      Future<Map> questions(String skill, {bool training = false}) async =>
          readJsonBody(await app.send(
            'GET',
            '$apiPrefix/adaptive/$childId/$skill${training ? '?training=1' : ''}',
            headers: parent,
          ));
      Future<int> train(int level, {int count = 8, int? other}) async =>
          (await app.send(
            'POST',
            '$apiPrefix/adaptive/$childId/training',
            headers: parent,
            jsonBody: {
              'skill': 'spelling',
              'answers': [
                for (var i = 0; i < count; i++)
                  {
                    'level': i == 3 ? other ?? level : level,
                    'ask': 'x',
                    'correct': i.isEven,
                  },
              ],
            },
          ))
              .statusCode;

      // Before any screening, by age.
      expect((await questions('spelling', training: true))['level'], 1);
      expect(await train(1), 201);
      expect((await mine())['open'], isEmpty);

      await completeAssessment(app, parent, childId);
      expect(await train(1), 201);
      expect(await train(1, count: 3), 422);
      expect(await train(6), 422);
      expect(await train(1, other: 2), 422);
      final before = await mine();
      expect(before['open'], contains('spelling'));
      expect(before['done'], isEmpty);
      expect(before['trained'], hasLength(2));
      expect((before['trained'] as List).first['correct'], 4);

      // A test never asks what was just trained.
      Future<void> apart() async => expect(
            jsonEncode((await questions('spelling'))['bank']),
            isNot(jsonEncode(
                (await questions('spelling', training: true))['bank'])),
          );
      await apart();
      final first = jsonEncode((await questions('spelling'))['bank']);
      expect(await save('spelling', 1, List.filled(8, true)), 201);
      expect(
        jsonEncode((await questions('spelling', training: true))['bank']),
        first,
      );
      expect((await questions('spelling', training: true))['level'], 5);
      await completeAssessment(app, parent, childId);
      await apart();
      expect(await startOf('spelling'), 5);
      final other = await authHeadersFor(app, email: 'other@example.com');
      expect(
        (await app.send(
                'GET', '$apiPrefix/adaptive/$childId/spelling?training=1',
                headers: other))
            .statusCode,
        404,
      );
    });

    test('refuses answers that do not fit', () async {
      await completeAssessment(app, parent, childId);
      expect(await save('dancing', 1, List.filled(8, true)), 422);
      expect(await save('reading', 1, [true]), 422);
      expect(await save('reading', 9, List.filled(8, true)), 422);
      expect(await save('reading', 3, List.filled(8, true)), 409);
      final response = await app.send(
        'POST',
        '$apiPrefix/adaptive/$childId',
        headers: parent,
        jsonBody: {
          'skill': 'reading',
          'start_level': 1,
          'answers': [
            for (var i = 0; i < 8; i++)
              {'level': 5, 'ask': 'x', 'correct': true},
          ],
        },
      );
      expect(response.statusCode, 422);
    });

    test('others see nothing; deleting the child deletes the tests', () async {
      await completeAssessment(app, parent, childId);
      expect(await save('reading', 1, List.filled(8, false)), 201);
      final other = await authHeadersFor(app, email: 'other@example.com');
      expect(await save('sounds', 1, List.filled(8, true), other), 404);
      final list = await readJsonList(
        await app.send('GET', '$apiPrefix/adaptive', headers: other),
      );
      expect(list.where((c) => (c as Map)['child_id'] == childId), isEmpty);
      await app.send('DELETE', '$apiPrefix/children/$childId', headers: parent);
      expect(await app.db.listAdaptiveTests(1), isEmpty);
      expect(await app.db.listAdaptiveTests(2), isEmpty);
    });
  });
}
