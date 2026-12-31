import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/adaptive_content.dart';
import '../core/constants.dart';
import '../core/errors.dart';
import '../core/security.dart';
import '../db/store.dart';
import '../models/models.dart';
import 'middleware.dart';
import 'validation.dart';

/// After this long the same skill has a new test again: the next day, also
/// when it is done a little earlier than the day before.
const _again = Duration(hours: 16);

void registerAdaptiveRoutes(
  Router router,
  String prefix,
  DatabaseStore db,
  SecurityService security,
) {
  /// The skills with a new test for a child, given what the account can see.
  List<String> open(
    Iterable<AssessmentRecord> assessments,
    Iterable<AdaptiveTestRecord> tests,
  ) {
    final finished = [
      for (final a in assessments)
        if (a.status == assessmentCompleted) a.completedAt ?? a.createdAt,
    ];
    if (finished.isEmpty) return const [];
    final latest = finished.reduce((a, b) => a.isAfter(b) ? a : b);
    final now = DateTime.now().toUtc();
    return [
      for (final skill in adaptiveSkills)
        if (tests.where((t) => t.skill == skill).every(
              (t) =>
                  t.createdAt.isBefore(latest) ||
                  now.difference(t.createdAt) >= _again,
            ))
          skill,
    ];
  }

  // Every child of the account in one answer, for the Adaptive tab.
  router.get('$prefix/adaptive', (Request request) async {
    final user = await requireCurrentUser(request, db, security);
    final (children, assessments, tests) = await (
      db.listAccessibleChildren(user.id),
      db.listOwnedAssessments(user.id),
      db.listAdaptiveTests(user.id),
    ).wait;
    return jsonResponse([
      for (final child in children)
        () {
          final own = assessments.where((a) => a.childId == child.id);
          final done = [
            for (final t in tests)
              if (t.childId == child.id) t,
          ];
          return {
            'child_id': child.id,
            'screened': own.any((a) => a.status == assessmentCompleted),
            'open': open(own, done),
            'done': [for (final t in done) t.toJson()],
          };
        }(),
    ]);
  });

  /// The level the next test of [skill] begins at: where the last one ended,
  /// or else what the latest finished screening shows.
  Future<int> startLevel(UserRecord user, int childId, String skill) async {
    final (tests, assessments) = await (
      db.listAdaptiveTests(user.id, childId: childId),
      db.listOwnedAssessments(user.id, childId: childId),
    ).wait;
    if (!open(assessments, tests).contains(skill)) {
      throw conflictException('There is no new test of this kind right now');
    }
    final last = tests.where((t) => t.skill == skill).lastOrNull;
    if (last != null) return last.endLevel;

    final finished = assessments.lastWhere(
      (a) => a.status == assessmentCompleted,
    );
    final byAge = adaptiveStartForAge(finished.ageGroup);
    final module = switch (skill) {
      'memory' => 'memory',
      'sounds' => 'phonological',
      _ => null,
    };
    if (module == null) return byAge;
    final marked = [
      for (final r in await db.listResponses(finished.id))
        if (r.activityKey == module && r.mark != null) r,
    ];
    if (marked.isEmpty) return byAge;
    final right = marked.where((r) => r.mark == 'correct');
    if (skill == 'memory') {
      final longest = right.fold(
        0,
        (n, r) => (r.response?.length ?? 0) > n ? r.response!.length : n,
      );
      return (longest - adaptiveFirstDigits + 1).clamp(1, adaptiveLevels);
    }
    // Fewer than half right: begin one level easier.
    return right.length * 2 < marked.length && byAge > 1 ? byAge - 1 : byAge;
  }

  String knownSkill(Object? value) {
    if (value is! String || !adaptiveSkills.contains(value)) {
      throw validationException('Unknown kind of adaptive test');
    }
    return value;
  }

  // The questions of one test.
  router.get('$prefix/adaptive/<childId>/<skill>', (
    Request request,
    String childId,
    String skill,
  ) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(childId, name: 'child_id');
    final child = await getAccessibleChild(db, user, id);
    knownSkill(skill);
    return jsonResponse({
      'skill': skill,
      'level': await startLevel(user, child.id, skill),
      'levels': adaptiveLevels,
      'questions': adaptiveQuestions,
      'first_digits': adaptiveFirstDigits,
      'bank': adaptiveBank(skill),
    });
  });

  // Saves a finished test.
  router.post('$prefix/adaptive/<childId>', (
    Request request,
    String childId,
  ) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(childId, name: 'child_id');
    final child = await getAccessibleChild(db, user, id);
    final body = await readJsonObject(request);
    final skill = knownSkill(body['skill']);
    final start = body['start_level'];
    final given = body['answers'];
    if (start is! int || start < 1 || start > adaptiveLevels) {
      throw validationException('start_level is not a level');
    }
    if (given is! List || given.length != adaptiveQuestions) {
      throw validationException('answers must hold $adaptiveQuestions answers');
    }
    final answers = [
      for (final item in given)
        switch (item) {
          {
            'level': final int level,
            'ask': final String ask,
            'correct': final bool correct,
          }
              when ask.length <= 200 =>
            (level: level, ask: ask, correct: correct),
          _ => throw validationException('An answer is not complete'),
        },
    ];
    final end = adaptiveEndLevel(start, [
      for (final a in answers) (a.level, a.correct),
    ]);
    if (end == null) {
      throw validationException('The levels do not follow the answers');
    }
    // Sent twice, for example after a lost connection: keep the first.
    if (await startLevel(user, child.id, skill) != start) {
      throw conflictException('This test began at another level');
    }
    final saved = await db.saveAdaptiveTest(
      childId: child.id,
      userId: user.id,
      skill: skill,
      startLevel: start,
      endLevel: end,
      answers: answers,
    );
    return jsonResponse(saved.toJson(), statusCode: 201);
  });
}
