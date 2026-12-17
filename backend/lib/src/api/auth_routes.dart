import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/errors.dart';
import '../core/google_auth.dart';
import '../core/security.dart';
import '../db/store.dart';
import '../models/models.dart';
import 'middleware.dart';
import 'validation.dart';

void registerAuthRoutes(
  Router router,
  String prefix,
  DatabaseStore db,
  SecurityService security,
  GoogleTokenVerifier? verifyGoogle,
) {
  Map<String, dynamic> authResponse(UserRecord user) => {
        'access_token': security.createAccessToken(user.id),
        'token_type': 'bearer',
        'expires_in': security.accessTokenExpireMinutes * 60,
        'user': user.toResponseJson(),
      };

  router.post('$prefix/auth/register', (Request request) async {
    final body = await readJsonObject(request);
    final data = validateRegisterRequest(body);

    final existing = await db.findUserByEmail(data.email);
    if (existing != null) {
      throw conflictException('An account with this email already exists');
    }

    try {
      final user = await db.createUser(
        email: data.email,
        passwordHash: security.hashPassword(data.password),
        role: data.role,
        fullName: data.fullName,
        phone: data.phone,
      );
      return jsonResponse(authResponse(user), statusCode: 201);
    } on DuplicateRecordException catch (error) {
      throw conflictException(error.message);
    }
  });

  router.post('$prefix/auth/login', (Request request) async {
    final body = await readJsonObject(request);
    final data = validateLoginRequest(body);

    final user = await db.findUserByEmail(data.email);
    if (user == null) {
      security.burnPasswordCheck(data.password);
      throw unauthorizedException('Invalid email or password');
    }
    if (!security.verifyPassword(data.password, user.passwordHash)) {
      throw unauthorizedException('Invalid email or password');
    }
    if (user.googleLinked) {
      throw unauthorizedException(
        'This account now uses "Sign in with Google".',
      );
    }
    return jsonResponse(authResponse(user));
  });

  // A first Google sign-in has no role yet: the server answers
  // `needs_profile`, and the app repeats the call with the missing details.
  router.post('$prefix/auth/google', (Request request) async {
    if (verifyGoogle == null) {
      throw validationException('Google sign-in is not set up on this server');
    }
    final body = await readJsonObject(request);
    final token = body['id_token'];
    if (token is! String || token.isEmpty || token.length > 4096) {
      throw validationException('A Google ID token is required');
    }
    final identity = await verifyGoogle(token);
    if (identity == null) {
      throw unauthorizedException('Google sign-in could not be verified');
    }

    final existing = await db.findUserByEmail(identity.email);
    if (existing != null) {
      // Google proves who owns the address; registration never did. So the
      // account moves to Google, and whoever set its password loses access.
      // The hash is kept, so this can be undone.
      if (existing.passwordHash != googleAccountHash &&
          !existing.googleLinked) {
        await db.linkGoogle(existing.id);
      }
      return jsonResponse(authResponse(existing));
    }

    if (body['role'] == null) {
      return jsonResponse({
        'needs_profile': true,
        'email': identity.email,
        'full_name': identity.name,
      });
    }

    final data = validateRegisterRequest({
      'full_name': body['full_name'] ?? identity.name,
      'phone': body['phone'],
      'role': body['role'],
      'email': identity.email,
      'password': 'unused-for-google', // only to satisfy the validator
    });
    try {
      final user = await db.createUser(
        email: data.email,
        passwordHash: googleAccountHash,
        role: data.role,
        fullName: data.fullName,
        phone: data.phone,
      );
      return jsonResponse(authResponse(user), statusCode: 201);
    } on DuplicateRecordException catch (error) {
      throw conflictException(error.message);
    }
  });

  router.get('$prefix/auth/me', (Request request) async {
    final user = await requireCurrentUser(request, db, security);
    return jsonResponse(user.toResponseJson());
  });
}
