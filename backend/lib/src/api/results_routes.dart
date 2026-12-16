import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/errors.dart';
import '../core/security.dart';
import '../db/store.dart';
import '../screening/service.dart';
import 'middleware.dart';
import 'validation.dart';

void registerResultRoutes(
  Router router,
  String prefix,
  DatabaseStore db,
  SecurityService security,
) {
  Future<Response> handleCreate(Request request) async {
    final user = await requireCurrentUser(request, db, security);
    final body = await readJsonObject(request);
    final data = validateResultCreate(body);

    final assessment = await getOwnedAssessment(db, user, data.assessmentId);
    final saved = await saveResult(db, assessment, data.output);
    return jsonResponse(saved.toResponseJson(), statusCode: 201);
  }

  Future<Response> handleList(Request request) async {
    final user = await requireCurrentUser(request, db, security);
    final results = await db.listOwnedResults(user.id);
    return jsonResponse([for (final r in results) r.toResponseJson()]);
  }

  router.post('$prefix/results/', handleCreate);
  router.post('$prefix/results', handleCreate);

  router.get('$prefix/results/', handleList);
  router.get('$prefix/results', handleList);

  router.get('$prefix/results/<resultId>', (
    Request request,
    String resultId,
  ) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(resultId, name: 'result_id');
    final result = await db.findOwnedResult(user.id, id);
    if (result == null) {
      throw notFoundException('Screening result not found');
    }
    return jsonResponse(result.toResponseJson());
  });
}
