import 'dart:io';

import '../core/constants.dart';
import '../core/errors.dart';
import '../db/store.dart';
import '../models/models.dart';
import 'adapter.dart';

const int _errorLimit = 500;

Future<ScreeningInput> buildScreeningInput(
  DatabaseStore db,
  AssessmentRecord assessment,
) async {
  final child = await db.findChildById(assessment.childId);
  if (child == null) {
    throw StateError('Child ${assessment.childId} not found for assessment');
  }
  return ScreeningInput(
    assessmentId: assessment.id,
    childId: assessment.childId,
    participantCode: child.participantCode,
    childAgeYears: child.ageYears,
    assessmentType: assessment.assessmentType,
    completedAt: assessment.completedAt,
    activityStatuses: {
      for (final activity in assessment.activities)
        activity.activityKey: activity.status,
    },
    inputs: const [],
  );
}

void requireCompleted(AssessmentRecord assessment) {
  if (assessment.status != assessmentCompleted) {
    throw conflictException(
      'Screening is only available for completed assessments',
    );
  }
}

/// Persists validated model output and marks inference completed atomically.
Future<ScreeningResultRecord> saveResult(
  DatabaseStore db,
  AssessmentRecord assessment,
  ScreeningModelOutput output,
) async {
  requireCompleted(assessment);
  if (assessment.result != null) {
    throw conflictException('A result already exists for this assessment');
  }
  try {
    return await db.saveResultAndCompleteInference(
      assessmentId: assessment.id,
      output: output,
    );
  } on DuplicateRecordException catch (error) {
    throw conflictException(error.message);
  }
}

Future<void> _recordFailure(
  DatabaseStore db,
  int assessmentId,
  String reason,
) async {
  final truncated =
      reason.length <= _errorLimit ? reason : reason.substring(0, _errorLimit);
  await db.setInferenceState(
    assessmentId: assessmentId,
    inferenceStatus: inferenceFailed,
    inferenceError: truncated,
  );
}

/// Runs the configured screening model for a completed assessment.
/// Returns `(result, created)`. `created` is false if a result already existed.
Future<({ScreeningResultRecord result, bool created})> runScreening(
  DatabaseStore db,
  AssessmentRecord assessment,
  ScreeningModelAdapter? adapter,
) async {
  requireCompleted(assessment);

  final existingResult = assessment.result;
  if (existingResult != null) {
    return (result: existingResult, created: false);
  }

  if (adapter == null) {
    throw const ApiHttpException(
      503,
      'No screening model is configured. The assessment is saved; '
      'screening can be requested once a model is connected.',
    );
  }

  await db.setInferenceState(
    assessmentId: assessment.id,
    inferenceStatus: inferencePending,
    inferenceError: null,
  );

  final Object? rawOutput;
  try {
    final input = await buildScreeningInput(db, assessment);
    rawOutput = await adapter.predict(input);
  } on ModelUnavailableError catch (error) {
    await _recordFailure(db, assessment.id, 'Model unavailable: $error');
    throw const ApiHttpException(503, 'The screening model is unavailable');
  } on InferenceError catch (error) {
    await _recordFailure(db, assessment.id, 'Inference failed: $error');
    throw const ApiHttpException(
      502,
      'The screening model could not produce a result',
    );
  } catch (error, stackTrace) {
    stderr.writeln(
      'Screening adapter crashed for assessment ${assessment.id}: $error\n$stackTrace',
    );
    await _recordFailure(
      db,
      assessment.id,
      'Inference failed: unexpected model error',
    );
    throw const ApiHttpException(
      502,
      'The screening model could not produce a result',
    );
  }

  final ScreeningModelOutput output;
  try {
    output = ScreeningModelOutput.validate(rawOutput);
  } on OutputValidationException catch (error) {
    await _recordFailure(
      db,
      assessment.id,
      'Invalid model output: ${error.errorCount} validation error(s)',
    );
    throw const ApiHttpException(
      502,
      'The screening model returned an invalid result',
    );
  }

  try {
    final saved = await saveResult(db, assessment, output);
    return (result: saved, created: true);
  } on ApiHttpException catch (error) {
    if (error.statusCode != 409) rethrow;
    final refreshed = await db.findOwnedAssessment(
      assessment.userId!,
      assessment.id,
    );
    if (refreshed?.result != null) {
      return (result: refreshed!.result!, created: false);
    }
    rethrow;
  }
}
