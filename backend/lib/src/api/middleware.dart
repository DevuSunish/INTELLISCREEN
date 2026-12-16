import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

import '../core/config.dart';
import '../core/errors.dart';
import '../core/security.dart';
import '../db/store.dart';
import '../models/models.dart';

Response jsonResponse(
  Object? body, {
  int statusCode = 200,
  Map<String, String> headers = const {},
}) {
  return Response(
    statusCode,
    body: jsonEncode(body),
    headers: {
      'content-type': 'application/json; charset=utf-8',
      ...headers,
    },
  );
}

/// Catches [ApiHttpException] and unexpected errors, formatting JSON responses.
Middleware errorHandlingMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on ApiHttpException catch (error) {
        return error.toResponse();
      } catch (error, stackTrace) {
        stderr.writeln(
            'Unhandled error on ${request.method} ${request.requestedUri}: $error\n$stackTrace');
        return jsonResponse(
          {'detail': 'Internal server error'},
          statusCode: 500,
        );
      }
    };
  };
}

/// Allows local Flutter web debug origins (`localhost` / `127.0.0.1`).
Middleware corsMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      final origin = request.headers['origin'];
      final allowOrigin =
          origin != null && BackendConfig.corsOriginRegex.hasMatch(origin)
              ? origin
              : null;

      Map<String, String> corsHeaders() => {
            if (allowOrigin != null) ...{
              'access-control-allow-origin': allowOrigin,
              'vary': 'Origin',
              'access-control-allow-methods':
                  'GET, POST, PUT, PATCH, DELETE, OPTIONS',
              'access-control-allow-headers': 'Authorization, Content-Type',
            },
          };

      if (request.method.toUpperCase() == 'OPTIONS') {
        return Response.ok('', headers: corsHeaders());
      }

      final response = await innerHandler(request);
      if (allowOrigin == null) return response;
      return response.change(headers: corsHeaders());
    };
  };
}

/// Resolves the bearer token to an existing account or throws 401.
Future<UserRecord> requireCurrentUser(
  Request request,
  DatabaseStore db,
  SecurityService security,
) async {
  final authHeader = request.headers['authorization'];
  if (authHeader == null || authHeader.isEmpty) {
    throw unauthorizedException('Bearer token required');
  }

  final spaceIdx = authHeader.indexOf(' ');
  if (spaceIdx <= 0) {
    throw unauthorizedException('Bearer token required');
  }
  final scheme = authHeader.substring(0, spaceIdx).toLowerCase();
  final token = authHeader.substring(spaceIdx + 1).trim();
  if (scheme != 'bearer' || token.isEmpty) {
    throw unauthorizedException('Bearer token required');
  }

  final int userId;
  try {
    userId = security.decodeAccessToken(token);
  } on InvalidTokenError {
    throw unauthorizedException('Invalid or expired access token');
  }

  final user = await db.findUserById(userId);
  if (user == null) {
    throw unauthorizedException('Account no longer exists');
  }
  return user;
}

Future<ChildProfileRecord> getAccessibleChild(
  DatabaseStore db,
  UserRecord user,
  int childId,
) async {
  final child = await db.findAccessibleChild(user.id, childId);
  if (child == null) {
    throw notFoundException('Child profile not found');
  }
  return child;
}

Future<AssessmentRecord> getOwnedAssessment(
  DatabaseStore db,
  UserRecord user,
  int assessmentId,
) async {
  final assessment = await db.findOwnedAssessment(user.id, assessmentId);
  if (assessment == null) {
    throw notFoundException('Assessment not found');
  }
  return assessment;
}
