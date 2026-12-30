import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/constants.dart';
import '../core/errors.dart';
import '../core/security.dart';
import '../db/store.dart';
import '../models/models.dart';
import '../storage/recording_storage.dart';
import 'middleware.dart';
import 'validation.dart';

void registerChildrenRoutes(
  Router router,
  String prefix,
  DatabaseStore db,
  SecurityService security,
  RecordingStorage storage,
) {
  Future<Response> handleCreate(Request request) async {
    final user = await requireCurrentUser(request, db, security);
    if (user.role == 'assessor') {
      throw const ApiHttpException(
        403,
        'Only a parent account can add a child. Use an invitation link.',
      );
    }
    final body = await readJsonObject(request);
    final data = validateChildCreate(body);

    try {
      final child = await db.createChild(
        participantCode: data.participantCode ?? _newChildCode(),
        ageYears: data.ageYears,
        gender: data.gender,
        grade: data.grade,
        ownerId: user.id,
        audioConsentAt: data.audioConsent ? DateTime.now().toUtc() : null,
        photoConsentAt: data.photoConsent ? DateTime.now().toUtc() : null,
        transcriptConsentAt:
            data.transcriptConsent ? DateTime.now().toUtc() : null,
      );
      return jsonResponse(
        child.toResponseJson(viewerId: user.id),
        statusCode: 201,
      );
    } on DuplicateRecordException catch (error) {
      throw conflictException(error.message);
    }
  }

  Future<Response> handleList(Request request) async {
    final user = await requireCurrentUser(request, db, security);
    final children = await db.listAccessibleChildren(user.id);
    return jsonResponse(
      [for (final c in children) c.toResponseJson(viewerId: user.id)],
    );
  }

  router.post('$prefix/children/', handleCreate);
  router.post('$prefix/children', handleCreate);

  router.get('$prefix/children/', handleList);
  router.get('$prefix/children', handleList);

  router.get('$prefix/children/<childId>',
      (Request request, String childId) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(childId, name: 'child_id');
    final child = await getAccessibleChild(db, user, id);
    return jsonResponse(child.toResponseJson(viewerId: user.id));
  });

  /// The child, if the signed-in account is its parent (owner).
  Future<ChildProfileRecord> ownChild(Request request, String childId) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(childId, name: 'child_id');
    final child = await getAccessibleChild(db, user, id);
    if (!child.isDemo && child.ownerId != user.id) {
      throw const ApiHttpException(403, "Only the child's parent can do this");
    }
    return child;
  }

  /// A one-time link the parent sends to an assessor.
  router.post('$prefix/children/<childId>/invites',
      (Request request, String childId) async {
    final child = await ownChild(request, childId);
    if (child.isDemo) throw conflictException('Demo profiles cannot be shared');
    final random = Random.secure();
    final code =
        base64Url.encode([for (var i = 0; i < 18; i++) random.nextInt(256)]);
    final expiresAt = DateTime.now().toUtc().add(inviteLifetime);
    await db.createInvite(
      childId: child.id,
      codeHash: _hashCode(code),
      expiresAt: expiresAt,
    );
    return jsonResponse(
      {
        'code': code,
        'link': 'intelliscreen://invite/$code',
        'expires_at': toUtcIso(expiresAt),
      },
      statusCode: 201,
    );
  });

  router.post('$prefix/invites/accept', (Request request) async {
    final user = await requireCurrentUser(request, db, security);
    if (user.role != 'assessor') {
      throw const ApiHttpException(
        403,
        'Invitation links can only be used by an assessor account',
      );
    }
    final body = await readJsonObject(request);
    final code = body['code'];
    if (code is! String || code.trim().isEmpty) {
      throw validationException('code is required');
    }
    final childId = await db.acceptInvite(
      codeHash: _hashCode(code.trim()),
      assessorId: user.id,
    );
    if (childId == null) {
      throw notFoundException(
        'This invitation link is not valid, was already used or has expired',
      );
    }
    final child = await getAccessibleChild(db, user, childId);
    return jsonResponse(child.toResponseJson(viewerId: user.id));
  });

  router.get('$prefix/children/<childId>/assessors',
      (Request request, String childId) async {
    final child = await ownChild(request, childId);
    return jsonResponse([
      for (final a in await db.listAssessors(child.id))
        {'id': a.id, 'full_name': a.fullName, 'email': a.email},
    ]);
  });

  /// An assessor takes a child off their own list. The parent keeps the child
  /// and everything recorded; a new invitation gives access again.
  router.delete('$prefix/children/<childId>/assessors/me',
      (Request request, String childId) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(childId, name: 'child_id');
    final child = await getAccessibleChild(db, user, id);
    if (child.isDemo || child.ownerId == user.id) {
      throw conflictException('This child was not shared with you');
    }
    await db.removeAssessor(child.id, user.id);
    return Response(204);
  });

  router.delete('$prefix/children/<childId>/assessors/<assessorId>',
      (Request request, String childId, String assessorId) async {
    final child = await ownChild(request, childId);
    await db.removeAssessor(
      child.id,
      parsePositiveIntId(assessorId, name: 'assessor_id'),
    );
    return Response(204);
  });

  /// Records or withdraws the guardian's consent to audio recording, to
  /// handwriting photos and to turning the reading into words.
  router.put('$prefix/children/<childId>/consent',
      (Request request, String childId) async {
    final child = await ownChild(request, childId);
    if (child.isDemo) {
      throw conflictException('Demo profiles do not need consent');
    }
    final consent = validateConsentUpdate(await readJsonObject(request));
    DateTime? when(bool given) => given ? DateTime.now().toUtc() : null;
    var updated = child;
    if (consent.audio case final given?) {
      updated = await db.setAudioConsent(child.id, when(given));
    }
    if (consent.photo case final given?) {
      updated = await db.setPhotoConsent(child.id, when(given));
    }
    if (consent.transcript case final given?) {
      updated = await db.setTranscriptConsent(child.id, when(given));
    }
    return jsonResponse(updated.toResponseJson(viewerId: child.ownerId));
  });

  /// Withdrawal: deletes the child, all their data and their recordings.
  router.delete('$prefix/children/<childId>',
      (Request request, String childId) async {
    final child = await ownChild(request, childId);
    if (child.isDemo) {
      throw conflictException('Demo profiles cannot be deleted');
    }
    final paths = await db.deleteChildData(child.id);
    for (final path in paths) {
      await storage.delete(path);
    }
    return Response(204);
  });
}

String _hashCode(String code) => sha256.convert(utf8.encode(code)).toString();

/// A random child code such as IS-7K4Q2M, without look-alike characters.
String _newChildCode() {
  const letters = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final random = Random.secure();
  return 'IS-${List.generate(6, (_) => letters[random.nextInt(letters.length)]).join()}';
}
