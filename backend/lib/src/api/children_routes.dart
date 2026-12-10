import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/errors.dart';
import '../core/security.dart';
import '../db/store.dart';
import 'middleware.dart';
import 'validation.dart';

void registerChildrenRoutes(
  Router router,
  String prefix,
  DatabaseStore db,
  SecurityService security,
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
}
