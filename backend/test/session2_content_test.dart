import 'dart:convert';
import 'dart:io';

import 'package:intelliscreen_backend/src/core/content.dart';
import 'package:test/test.dart';

import 'test_helpers.dart';

/// Session 2 of one age group, as written in the assessor's guide.
String _guide(String ageGroup) {
  final guide = File('../ASSESSOR_QUESTION_GUIDE.md')
      .readAsStringSync()
      .replaceAll('\r\n', '\n');
  final title = '### Age ${ageGroup.replaceAll('-', '–')} : Session 2';
  final start = guide.indexOf(title);
  expect(start, isNot(-1), reason: title);
  return guide.substring(start, guide.indexOf('\n---', start));
}

void main() {
  for (final ageGroup in ageGroups) {
    test('Session 2 of ages $ageGroup is what the guide says', () {
      final guide = _guide(ageGroup);
      final content = sessionContent(ageGroup, session2Id);
      final writing = content['handwriting'] as Map;
      final reading = content['reading'] as Map;
      final ran = content['ran'] as Map;
      for (final text in [
        '"${(writing['copy'] as Map)['text']}"',
        '"${(writing['dictation'] as Map)['text']}"',
        '"${reading['passage']}"',
        '*${reading['title']}*',
        for (final part in [
          writing['copy'],
          writing['dictation'],
          reading,
          ran
        ])
          '`${(part as Map)['id']}`',
      ]) {
        expect(guide, contains(text));
      }

      // Items: the same number, in the same order, with the same answers.
      final lines = [
        for (final line in guide.split('\n'))
          if (RegExp(r'^\s*- \*\*(Q|Item )\d+:').hasMatch(line)) line,
      ];
      final items = phonologicalItems(ageGroup, session2Id).values.toList();
      expect(items, hasLength(lines.length));
      for (final (i, line) in lines.indexed) {
        final [asked, ...answer] = line.split('➔');
        final expected = answer.isEmpty
            ? null
            : RegExp('`(.+?)`').firstMatch(answer.single)!.group(1);
        final item = items[i];
        expect(
          (item['expected'] as String?)?.toLowerCase(),
          expected?.toLowerCase(),
          reason: line,
        );
        // Every word and sound of the guide's line is in the question.
        final shown = '${item['question']} ${item['stimulus'] ?? ''}';
        final words = RegExp(r'/\w+/|\w+')
            .allMatches(asked.split(':**').last)
            .map((m) => m.group(0)!)
            .where((w) => !{'Letter', 'shown'}.contains(w));
        for (final word in words) {
          expect(shown, contains(word), reason: line);
        }
      }

      final rows = [
        for (final line in guide.split('\n'))
          if (RegExp(r'^\s*\| \**Row \d').hasMatch(line))
            [
              for (final cell in line.split('|').sublist(2, 7))
                cell.trim().split(' ').last,
            ],
      ];
      expect(
        [
          for (final row in ran['rows'] as List)
            [for (final cell in row as List) (cell as Map)['label']],
        ],
        rows,
      );

      final memory = content['memory'] as Map;
      expect(memory['condition'], 'BACKWARD');
      final trials = [
        for (final level in memory['levels'] as List)
          ...((level as Map)['trials'] as List),
      ];
      expect(
        [for (final t in trials) '$t'],
        [
          for (final m in RegExp(r'\[[\d, ]+\]').allMatches(guide)) m.group(0),
        ],
      );
      expect(
        memoryTrials(ageGroup, session2Id).values.first,
        (trials.first as List).reversed.join(),
      );
      // No item id is shared with Session 1.
      Set<String> ids(String session) => {
            ...phonologicalItems(ageGroup, session).keys,
            ...memoryTrials(ageGroup, session).keys,
            ...timedItemIds(ageGroup, session).keys,
          };
      expect(ids(session1).intersection(ids(session2Id)), isEmpty);
    });
  }

  test("the app's tests use the same content", () {
    expect(
      jsonDecode(File('../frontend/test/session2.json').readAsStringSync()),
      {for (final a in ageGroups) a: sessionContent(a, session2Id)},
    );
  });

  test('a Session 2 assessment is started, answered and completed', () async {
    final app = TestApp();
    addTearDown(app.dispose);
    await app.init();
    final headers = await authHeadersFor(app, email: 'one@example.com');
    final childId = await demoChildId(app, headers);
    Future<Map<String, dynamic>> post(Object? session, int status) async {
      final response = await app.send(
        'POST',
        '$apiPrefix/assessments/',
        headers: headers,
        jsonBody: {
          'child_id': childId,
          'age_group': '5-7',
          if (session != null) 'session': session,
        },
      );
      expect(response.statusCode, status);
      return jsonDecode(await response.readAsString()) as Map<String, dynamic>;
    }

    await post('S03', 422);
    final started = await post('S02', 201);
    expect(started['session'], 'S02');
    final id = started['id'] as int;
    Future<Map<String, dynamic>> save(String item, Map<String, Object?> body,
        [int status = 200]) async {
      final response = await app.send(
        'PUT',
        '$apiPrefix/assessments/$id/responses/$item',
        headers: headers,
        jsonBody: body,
      );
      expect(response.statusCode, status);
      return jsonDecode(await response.readAsString()) as Map<String, dynamic>;
    }

    expect(
        (await save('PA_5-7_S02_Q4', {'response': 'No'}))['mark'], 'correct');
    expect(
        (await save('GP_5-7_S02_Q1', {'mark': 'correct'}))['mark'], 'correct');
    // Backwards: 4 7 is answered with 7 4.
    expect((await save('MEM_5-7_S02_L1_T1', {'response': '74'}))['mark'],
        'correct');
    expect((await save('MEM_5-7_S02_L1_T1', {'response': '47'}))['mark'],
        'incorrect');
    await save('PA_5-7_S01_Q1', {'response': 'Hat'}, 404);

    await completeAllActivities(app, headers, id, '5-7', session2Id);
    final done = await app.send(
      'PATCH',
      '$apiPrefix/assessments/$id/status',
      headers: headers,
      jsonBody: {'status': 'completed'},
    );
    expect(done.statusCode, 200);
  });
}
