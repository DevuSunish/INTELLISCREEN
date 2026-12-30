import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/screens/splash_screen.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/services/google_identity.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeGoogle extends GoogleIdentity {
  @override
  bool get isAvailable => true;

  @override
  Future<String?> idToken() async => 'google-token';
}

void main() {
  testWidgets('a first Google sign-in collects the role and phone', (
    tester,
  ) async {
    // Not a new device, so the introduction is not shown.
    FlutterSecureStorage.setMockInitialValues({
      'intelliscreen_intro_seen': 'yes',
    });
    AuthSession.instance.signOut();
    final real = GoogleIdentity.shared;
    GoogleIdentity.shared = FakeGoogle();
    addTearDown(() => GoogleIdentity.shared = real);

    final sent = <Map<String, dynamic>>[];
    ApiClient.shared = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      httpClient: MockClient((request) async {
        var body = <String, dynamic>{};
        if (request.url.path.endsWith('/auth/google')) {
          final data = jsonDecode(request.body) as Map<String, dynamic>;
          sent.add(data);
          body = data['role'] == null
              ? {
                  'needs_profile': true,
                  'email': 'asha@example.com',
                  'full_name': 'Asha Menon',
                }
              : {
                  'access_token': 't',
                  'expires_in': 3600,
                  'user': {
                    'id': 5,
                    'email': 'asha@example.com',
                    'role': data['role'],
                    'full_name': data['full_name'],
                  },
                };
        } else if (request.url.path.endsWith('/children/')) {
          return http.Response('[]', 200);
        }
        return http.Response(jsonEncode(body), 200);
      }),
    );
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MyApp());
    await tester.pump(SplashScreen.duration);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in with Google'));
    await tester.pumpAndSettle();
    expect(find.text('Finish signing up'), findsOneWidget);

    // The role is a required choice.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Please choose Parent or Assessor'), findsOneWidget);
    expect(sent, hasLength(1));

    await tester.tap(find.text('Assessor'));
    await tester.enterText(find.byType(TextFormField).at(1), '+91 98765 43210');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(sent.last, {
      'id_token': 'google-token',
      'full_name': 'Asha Menon',
      'role': 'assessor',
      'phone': '+91 98765 43210',
    });
    expect(find.text('Screening Dashboard'), findsOneWidget);
  });
}
