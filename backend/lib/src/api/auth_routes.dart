import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../core/errors.dart';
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
    return jsonResponse(authResponse(user));
  });

  router.get('$prefix/auth/me', (Request request) async {
    final user = await requireCurrentUser(request, db, security);
    return jsonResponse(user.toResponseJson());
  });
}
