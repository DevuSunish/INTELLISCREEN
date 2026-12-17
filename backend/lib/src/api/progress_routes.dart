import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/constants.dart';
import '../core/security.dart';
import '../db/store.dart';
import 'middleware.dart';
import 'validation.dart';

void registerProgressRoutes(
  Router router,
  String prefix,
  DatabaseStore db,
  SecurityService security,
) {
  router.get('$prefix/progress/<childId>', (
    Request request,
    String childId,
  ) async {
    final user = await requireCurrentUser(request, db, security);
    final id = parsePositiveIntId(childId, name: 'child_id');
    final child = await getAccessibleChild(db, user, id);

    // A copy: the store may return an unmodifiable empty list.
    final assessments =
        (await db.listOwnedAssessments(user.id, childId: id)).toList();
    assessments.sort((a, b) {
      final dateCmp = b.createdAt.compareTo(a.createdAt);
      if (dateCmp != 0) return dateCmp;
      return b.id.compareTo(a.id);
    });

    final completedCount =
        assessments.where((a) => a.status == assessmentCompleted).length;
    final inProgressCount =
        assessments.where((a) => a.status == assessmentInProgress).length;
    final resultsAvailable = assessments.where((a) => a.result != null).length;

    return jsonResponse({
      'child_id': child.id,
      'participant_code': child.participantCode,
      'total_assessments': assessments.length,
      'completed_assessments': completedCount,
      'in_progress_assessments': inProgressCount,
      'results_available': resultsAvailable,
      'assessment_history': [
        for (final a in assessments) a.toHistoryItemJson(),
      ],
    });
  });
}
