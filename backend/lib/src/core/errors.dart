import 'dart:convert';

import 'package:shelf/shelf.dart';

/// HTTP exception serialized as `{"detail": ...}` to match the Flutter client.
class ApiHttpException implements Exception {
  final int statusCode;
  final Object detail;
  final Map<String, String> headers;

  const ApiHttpException(
    this.statusCode,
    this.detail, {
    this.headers = const {},
  });

  Response toResponse() {
    return Response(
      statusCode,
      body: jsonEncode({'detail': detail}),
      headers: {
        'content-type': 'application/json; charset=utf-8',
        ...headers,
      },
    );
  }

  @override
  String toString() => 'ApiHttpException($statusCode, $detail)';
}

ApiHttpException unauthorizedException(String detail) => ApiHttpException(
      401,
      detail,
      headers: {'www-authenticate': 'Bearer'},
    );

ApiHttpException notFoundException(String detail) =>
    ApiHttpException(404, detail);

ApiHttpException conflictException(String detail) =>
    ApiHttpException(409, detail);

ApiHttpException validationException(String message) => ApiHttpException(
      422,
      [
        {'msg': 'Value error, $message'},
      ],
    );
