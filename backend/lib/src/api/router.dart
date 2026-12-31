import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/config.dart';
import '../core/google_auth.dart';
import '../core/security.dart';
import '../core/speech_to_text.dart';
import '../db/store.dart';
import '../storage/recording_storage.dart';
import 'adaptive_routes.dart';
import 'assessments_routes.dart';
import 'auth_routes.dart';
import 'children_routes.dart';
import 'middleware.dart';
import 'progress_routes.dart';
import 'results_routes.dart';

/// Builds the full Shelf HTTP handler for the INTELLISCREEN API.
Handler buildApiHandler({
  required DatabaseStore db,
  required SecurityService security,
  required ScreeningAdapterProvider adapterProvider,
  required RecordingStorage recordingStorage,
  GoogleTokenVerifier? verifyGoogle,
  Transcriber? transcribe,
}) {
  final router = Router();
  const prefix = BackendConfig.apiV1Prefix;

  router.get('/', (Request _) {
    return jsonResponse({
      'message': 'Welcome to INTELLISCREEN Backend',
      'status': 'running',
    });
  });

  router.get('$prefix/health', (Request _) {
    return jsonResponse({
      'status': 'ok',
      'service': 'intelliscreen-api',
      'database': 'postgresql',
    });
  });

  registerAuthRoutes(router, prefix, db, security, verifyGoogle);
  registerChildrenRoutes(router, prefix, db, security, recordingStorage);
  registerAssessmentRoutes(
    router,
    prefix,
    db,
    security,
    adapterProvider,
    recordingStorage,
    transcribe,
  );
  registerResultRoutes(router, prefix, db, security);
  registerProgressRoutes(router, prefix, db, security);
  registerAdaptiveRoutes(router, prefix, db, security);

  return const Pipeline()
      .addMiddleware(corsMiddleware())
      .addMiddleware(errorHandlingMiddleware())
      .addHandler(router.call);
}
