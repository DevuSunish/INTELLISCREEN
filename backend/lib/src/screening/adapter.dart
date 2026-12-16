import 'dart:async';

/// A stored input captured during an activity (audio, image, ...).
///
/// The app does not capture or upload any inputs yet, so [ScreeningInput.inputs]
/// is always empty today. See `docs/MULTIMODAL_INTEGRATION.md`.
class InputReference {
  final String activityKey;
  final String modality;
  final String storageKey;
  final String contentType;

  const InputReference({
    required this.activityKey,
    required this.modality,
    required this.storageKey,
    required this.contentType,
  });
}

/// Everything the application knows about a completed assessment.
class ScreeningInput {
  final int assessmentId;
  final int childId;
  final String participantCode;
  final int? childAgeYears;
  final String assessmentType;
  final DateTime? completedAt;
  final Map<String, String> activityStatuses;
  final List<InputReference> inputs;

  const ScreeningInput({
    required this.assessmentId,
    required this.childId,
    required this.participantCode,
    this.childAgeYears,
    required this.assessmentType,
    this.completedAt,
    required this.activityStatuses,
    this.inputs = const [],
  });
}

class OutputValidationException implements Exception {
  final List<String> errors;
  const OutputValidationException(this.errors);

  int get errorCount => errors.length;

  @override
  String toString() => 'OutputValidationException(${errors.join('; ')})';
}

/// What a screening model produces. Validated before anything is saved.
class ScreeningModelOutput {
  static const Set<String> _allowedKeys = {
    'model_version',
    'result_category',
    'confidence_score',
    'modality_scores',
  };

  final String modelVersion;
  final String resultCategory;
  final double? confidenceScore;
  final Map<String, double>? modalityScores;

  const ScreeningModelOutput({
    required this.modelVersion,
    required this.resultCategory,
    this.confidenceScore,
    this.modalityScores,
  });

  /// Constructs without validating — intended only for testing invalid outputs.
  const ScreeningModelOutput.unvalidated({
    required this.modelVersion,
    required this.resultCategory,
    this.confidenceScore,
    this.modalityScores,
  });

  Map<String, dynamic> toMap() => {
        'model_version': modelVersion,
        'result_category': resultCategory,
        'confidence_score': confidenceScore,
        'modality_scores': modalityScores,
      };

  factory ScreeningModelOutput.validate(Object? raw) {
    if (raw is ScreeningModelOutput) {
      return ScreeningModelOutput.validate(raw.toMap());
    }
    if (raw is! Map) {
      throw const OutputValidationException(['Expected an object']);
    }

    final errors = <String>[];
    for (final key in raw.keys) {
      if (key is! String || !_allowedKeys.contains(key)) {
        errors.add('Extra inputs are not permitted ($key)');
      }
    }

    final modelVersion = raw['model_version'];
    if (modelVersion is! String ||
        modelVersion.isEmpty ||
        modelVersion.length > 50) {
      errors.add('model_version must be 1-50 characters');
    }

    final resultCategory = raw['result_category'];
    if (resultCategory is! String ||
        resultCategory.isEmpty ||
        resultCategory.length > 50) {
      errors.add('result_category must be 1-50 characters');
    }

    final rawConfidence = raw['confidence_score'];
    double? confidenceScore;
    if (rawConfidence != null) {
      if (rawConfidence is! num) {
        errors.add('confidence_score must be a number');
      } else {
        final value = rawConfidence.toDouble();
        if (value.isNaN || value.isInfinite || value < 0 || value > 1) {
          errors.add('confidence_score must be between 0 and 1');
        } else {
          confidenceScore = value;
        }
      }
    }

    final rawModality = raw['modality_scores'];
    Map<String, double>? modalityScores;
    if (rawModality != null) {
      if (rawModality is! Map) {
        errors.add('modality_scores must be an object');
      } else if (rawModality.length > 20) {
        errors.add('At most 20 modality scores are allowed');
      } else {
        final parsed = <String, double>{};
        for (final entry in rawModality.entries) {
          final name = entry.key;
          final scoreRaw = entry.value;
          if (name is! String || name.trim().isEmpty || name.length > 50) {
            errors.add('Modality names must be 1-50 characters');
            continue;
          }
          if (scoreRaw is! num) {
            errors.add('Modality score for "$name" must be a number');
            continue;
          }
          final score = scoreRaw.toDouble();
          if (score.isNaN || score.isInfinite || score < 0 || score > 1) {
            errors.add('Modality scores must be between 0 and 1');
            continue;
          }
          parsed[name] = score;
        }
        modalityScores = parsed;
      }
    }

    if (errors.isNotEmpty) {
      throw OutputValidationException(errors);
    }

    return ScreeningModelOutput(
      modelVersion: modelVersion as String,
      resultCategory: resultCategory as String,
      confidenceScore: confidenceScore,
      modalityScores: modalityScores,
    );
  }
}

/// The model cannot run right now (e.g. weights or service unavailable).
class ModelUnavailableError implements Exception {
  final String message;
  const ModelUnavailableError(this.message);

  @override
  String toString() => message;
}

/// The model ran but could not produce a result for this input.
class InferenceError implements Exception {
  final String message;
  const InferenceError(this.message);

  @override
  String toString() => message;
}

/// INTELLISCREEN_SCREENING_ADAPTER does not point at a usable adapter.
class ScreeningAdapterConfigError implements Exception {
  final String message;
  const ScreeningAdapterConfigError(this.message);

  @override
  String toString() => message;
}

/// Contract for the screening-model implementation.
abstract interface class ScreeningModelAdapter {
  /// Return a [ScreeningModelOutput] (or Map with the same fields) for one
  /// assessment. Throw [ModelUnavailableError] or [InferenceError] instead of
  /// returning a placeholder.
  FutureOr<Object?> predict(ScreeningInput screeningInput);
}

typedef ScreeningAdapterFactory = ScreeningModelAdapter Function();

/// Built-in registry of named screening adapters.
///
/// Register concrete multimodal adapter factories here before starting the server,
/// and select one with `INTELLISCREEN_SCREENING_ADAPTER=<name>`.
final Map<String, ScreeningAdapterFactory> defaultScreeningAdapters = {};

ScreeningModelAdapter? loadAdapter(
  String spec, {
  Map<String, ScreeningAdapterFactory>? registry,
}) {
  final trimmed = spec.trim();
  if (trimmed.isEmpty) return null;

  final available = registry ?? defaultScreeningAdapters;
  final factory = available[trimmed];
  if (factory == null) {
    throw ScreeningAdapterConfigError(
      'Unknown screening adapter "$trimmed". Register it in defaultScreeningAdapters first.',
    );
  }
  return factory();
}
