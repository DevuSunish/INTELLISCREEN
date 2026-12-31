import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/adaptive.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/services/report_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the report is a PDF, with or without screenings', () async {
    const child = ChildRecord(
      backendId: 1,
      participantCode: 'P-01',
      name: 'Anu Mathew',
      age: 7,
      grade: 'Grade 2',
      gender: 'Not recorded',
      isDemoRecord: false,
    );
    final empty = await buildScreeningReport(
      child,
      const ChildProgress(
        childId: 1,
        participantCode: 'P-01',
        totalAssessments: 0,
        completedAssessments: 0,
        inProgressAssessments: 0,
        resultsAvailable: 0,
        history: [],
      ),
      responses: const {},
    );
    final full = await buildScreeningReport(
      child,
      ChildProgress(
        childId: 1,
        participantCode: 'P-01',
        totalAssessments: 1,
        completedAssessments: 1,
        inProgressAssessments: 0,
        resultsAvailable: 0,
        history: [
          AssessmentSummary(
            id: 5,
            assessmentType: 'screening',
            status: AssessmentStatus.completed,
            ageGroup: '5-7',
            createdAt: DateTime(2026, 12, 17),
          ),
        ],
      ),
      responses: const {
        5: [
          SavedResponse(
            itemId: 'pa-1',
            activityKey: 'phonological',
            mark: ItemMark.correct,
            remarks: 'Answered slowly',
          ),
          SavedResponse(itemId: 'ran-1', activityKey: 'ran', durationMs: 21500),
        ],
      },
    );
    final result = AdaptiveResult(
      skill: AdaptiveSkill.sounds,
      startLevel: 1,
      endLevel: 3,
      correct: 6,
      questions: 8,
      date: DateTime(2026, 12, 30),
    );
    final practice = await buildScreeningReport(
      child,
      const ChildProgress(
        childId: 1,
        participantCode: 'P-01',
        totalAssessments: 0,
        completedAssessments: 0,
        inProgressAssessments: 0,
        resultsAvailable: 0,
        history: [],
      ),
      responses: const {},
      adaptive: AdaptiveChild(
        childId: 1,
        screened: true,
        open: const [],
        done: [result],
        trained: [result],
      ),
    );
    expect(practice.length, greaterThan(empty.length));
    for (final bytes in [empty, full, practice]) {
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    }
    File('build/sample_report.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(full);
  });
}
