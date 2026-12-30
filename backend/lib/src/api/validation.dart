import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../core/constants.dart';
import '../core/content.dart';
import '../core/errors.dart';
import '../screening/adapter.dart';

final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Digits with optional leading +, spaces, dashes and brackets.
final RegExp _phonePattern = RegExp(r'^\+?[0-9 ()\-]+$');

String normalizeEmail(String value) => value.trim().toLowerCase();

Future<Map<String, dynamic>> readJsonObject(Request request) async {
  final raw = await request.readAsString();
  if (raw.trim().isEmpty) {
    throw validationException('Request body must be a JSON object');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    throw validationException('Malformed JSON request body');
  }
  if (decoded is! Map) {
    throw validationException('Request body must be a JSON object');
  }
  return Map<String, dynamic>.from(decoded);
}

int parsePositiveIntId(String raw, {String name = 'id'}) {
  final value = int.tryParse(raw);
  if (value == null || value <= 0) {
    throw validationException('Invalid integer $name');
  }
  return value;
}

({
  String email,
  String password,
  String role,
  String fullName,
  String? phone,
}) validateRegisterRequest(Map<String, dynamic> body) {
  final (:fullName, :phone) = validateNameAndPhone(body);

  final rawEmail = body['email'];
  if (rawEmail is! String || rawEmail.length > 255) {
    throw validationException('A valid email address is required');
  }
  final email = normalizeEmail(rawEmail);
  if (!_emailPattern.hasMatch(email)) {
    throw validationException('A valid email address is required');
  }

  final password = validateNewPassword(body['password']);

  final rawRole = body['role'] ?? 'parent';
  if (rawRole is! String || !userRoles.contains(rawRole)) {
    throw validationException('Role must be parent or assessor');
  }

  return (
    email: email,
    password: password,
    role: rawRole,
    fullName: fullName,
    phone: phone,
  );
}

String validateNewPassword(Object? password) {
  if (password is! String || password.length < 8 || password.length > 128) {
    throw validationException('Password must be between 8 and 128 characters');
  }
  return password;
}

({String fullName, String? phone}) validateNameAndPhone(
  Map<String, dynamic> body,
) {
  final rawName = body['full_name'];
  if (rawName is! String || rawName.length > 100) {
    throw validationException('Full name is required');
  }
  final fullName = rawName.trim().split(RegExp(r'\s+')).join(' ');
  if (fullName.length < 2) {
    throw validationException('Full name is required');
  }

  final rawPhone = body['phone'];
  String? phone;
  if (rawPhone != null) {
    if (rawPhone is! String || rawPhone.length > 30) {
      throw validationException('Enter a valid phone number');
    }
    final trimmed = rawPhone.trim();
    if (trimmed.isNotEmpty) {
      final digits = trimmed.runes.where((r) => r >= 0x30 && r <= 0x39).length;
      if (!_phonePattern.hasMatch(trimmed) || digits < 7 || digits > 15) {
        throw validationException('Enter a valid phone number');
      }
      phone = trimmed;
    }
  }
  return (fullName: fullName, phone: phone);
}

({String email, String password}) validateLoginRequest(
  Map<String, dynamic> body,
) {
  final rawEmail = body['email'];
  if (rawEmail is! String || rawEmail.isEmpty || rawEmail.length > 255) {
    throw validationException('Email is required');
  }
  final password = body['password'];
  if (password is! String || password.isEmpty || password.length > 128) {
    throw validationException('Password is required');
  }
  return (email: normalizeEmail(rawEmail), password: password);
}

String? _optionalText(Map<String, dynamic> body, String key, int maxLength) {
  final value = body[key];
  if (value == null) return null;
  if (value is! String || value.length > maxLength) {
    throw validationException('$key must be at most $maxLength characters');
  }
  return value;
}

({
  String? participantCode,
  int? ageYears,
  String? gender,
  String? grade,
  bool audioConsent,
  bool photoConsent,
  bool transcriptConsent,
}) validateChildCreate(Map<String, dynamic> body) {
  // Left out by the app, so that the server makes a random code.
  final rawCode = body['participant_code'];
  String? code;
  if (rawCode != null) {
    if (rawCode is! String || rawCode.length > 50 || rawCode.trim().isEmpty) {
      throw validationException('participant_code must be 1-50 characters');
    }
    code = rawCode.trim();
  }
  final rawAge = body['age_years'];
  int? ageYears;
  if (rawAge != null) {
    if (rawAge is! int || rawAge < 3 || rawAge > 18) {
      throw validationException('age_years must be between 3 and 18');
    }
    ageYears = rawAge;
  }
  return (
    participantCode: code,
    ageYears: ageYears,
    gender: _optionalText(body, 'gender', 30),
    grade: _optionalText(body, 'grade', 30),
    audioConsent: _optionalBool(body, 'audio_consent'),
    photoConsent: _optionalBool(body, 'photo_consent'),
    transcriptConsent: _optionalBool(body, 'transcript_consent'),
  );
}

bool _optionalBool(Map<String, dynamic> body, String key) {
  final value = body[key];
  if (value == null) return false;
  if (value is! bool) throw validationException('$key must be true or false');
  return value;
}

/// A consent update: `consent` is for audio, `photo_consent` for handwriting
/// photos, `transcript_consent` for turning the reading into words. One left
/// out stays as it is.
({bool? audio, bool? photo, bool? transcript}) validateConsentUpdate(
    Map<String, dynamic> body) {
  final audio = body['consent'];
  final photo = body['photo_consent'];
  final transcript = body['transcript_consent'];
  if (audio is! bool? ||
      photo is! bool? ||
      transcript is! bool? ||
      (audio == null && photo == null && transcript == null)) {
    throw validationException('consent must be true or false');
  }
  return (audio: audio, photo: photo, transcript: transcript);
}

({int childId, String assessmentType, String ageGroup, String session})
    validateAssessmentCreate(
  Map<String, dynamic> body,
) {
  final childId = body['child_id'];
  if (childId is! int || childId <= 0) {
    throw validationException('child_id must be a positive integer');
  }
  final type = body['assessment_type'] ?? assessmentTypeScreening;
  if (type is! String || type != assessmentTypeScreening) {
    throw validationException(
        'assessment_type must be "$assessmentTypeScreening"');
  }
  // Chosen by the assessor.
  final ageGroup = body['age_group'];
  if (ageGroup is! String || !ageGroups.contains(ageGroup)) {
    throw validationException(
        'age_group must be one of: ${ageGroups.join(', ')}');
  }
  final session = body['session'] ?? session1;
  if (session is! String || !sessions.contains(session)) {
    throw validationException('session must be one of: ${sessions.join(', ')}');
  }
  return (
    childId: childId,
    assessmentType: type,
    ageGroup: ageGroup,
    session: session,
  );
}

String validateAssessmentStatusUpdate(Map<String, dynamic> body) {
  final status = body['status'];
  if (status is! String || !assessmentStatuses.contains(status)) {
    throw validationException(
      'status must be one of: ${assessmentStatuses.join(', ')}',
    );
  }
  return status;
}

String validateActivityStatusUpdate(Map<String, dynamic> body) {
  final status = body['status'];
  if (status is! String || !activityStatuses.contains(status)) {
    throw validationException(
      'status must be one of: ${activityStatuses.join(', ')}',
    );
  }
  return status;
}

/// Body of PUT /assessments/{id}/responses/{item_id}. Phonological items take
/// `mark` (open items) or `response` (multiple choice, marked automatically),
/// plus optional remarks. Timed items take `duration_ms`.
({String? response, String? mark, String? remarks, int? durationMs})
    validateItemResponseUpdate(Map<String, dynamic> body) {
  final response = _optionalText(body, 'response', 200);
  final remarks = _optionalText(body, 'remarks', 2000);

  final mark = body['mark'];
  if (mark != null && (mark is! String || !marks.contains(mark))) {
    throw validationException('mark must be one of: ${marks.join(', ')}');
  }

  final durationMs = body['duration_ms'];
  if (durationMs != null &&
      (durationMs is! int ||
          durationMs <= 0 ||
          durationMs > 6 * 60 * 60 * 1000)) {
    throw validationException('duration_ms must be between 1 and 21600000');
  }
  return (
    response: response,
    mark: mark as String?,
    remarks: remarks,
    durationMs: durationMs as int?,
  );
}

({int assessmentId, ScreeningModelOutput output}) validateResultCreate(
  Map<String, dynamic> body,
) {
  final assessmentId = body['assessment_id'];
  if (assessmentId is! int || assessmentId <= 0) {
    throw validationException('assessment_id must be a positive integer');
  }
  final outputMap = Map<String, dynamic>.from(body)..remove('assessment_id');
  try {
    final output = ScreeningModelOutput.validate(outputMap);
    return (assessmentId: assessmentId, output: output);
  } on OutputValidationException catch (error) {
    throw ApiHttpException(
      422,
      [
        for (final msg in error.errors) {'msg': 'Value error, $msg'},
      ],
    );
  }
}
