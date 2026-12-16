import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/errors.dart';
import '../core/security.dart';
import '../db/store.dart';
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
    final body = await readJsonObject(request);
    final data = validateChildCreate(body);

    try {
      final child = await db.createChild(
        participantCode: data.participantCode,
        ageYears: data.ageYears,
        gender: data.gender,
        grade: data.grade,
        ownerId: user.id,
        audioConsentAt: data.audioConsent ? DateTime.now().toUtc() : null,
      );
      return jsonResponse(child.toResponseJson(), statusCode: 201);
    } on DuplicateRecordException catch (error) {
      throw conflictException(error.message);
    }
  }

  Future<Response> handleList(Request request) async {
    final user = await requireCurrentUser(request, db, security);
    final children = await db.listAccessibleChildren(user.id);
    return jsonResponse([for (final c in children) c.toResponseJson()]);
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
    return jsonResponse(child.toResponseJson());
  });

  /// Records or withdraws the guardian's consent to audio recording.
  router.put('$prefix/children/<childId>/consent',
      (Request request, String childId) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(childId, name: 'child_id');
    final child = await getAccessibleChild(db, user, id);
    if (child.isDemo) {
      throw conflictException('Demo profiles do not need consent');
    }
    final consent = validateConsentUpdate(await readJsonObject(request));
    final updated = await db.setAudioConsent(
      child.id,
      consent ? DateTime.now().toUtc() : null,
    );
    return jsonResponse(updated.toResponseJson());
  });

  /// Withdrawal: deletes the child, all their data and their recordings.
  router.delete('$prefix/children/<childId>',
      (Request request, String childId) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(childId, name: 'child_id');
    final child = await getAccessibleChild(db, user, id);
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
