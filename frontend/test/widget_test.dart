import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/models/user_role.dart';
import 'package:frontend/screens/children_screen.dart';
import 'package:frontend/screens/splash_screen.dart';
import 'package:frontend/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void useBackend(Future<http.Response> Function(http.Request request) handler) {
  ApiClient.shared = ApiClient(
    baseUrl: 'http://test.local/api/v1',
    httpClient: MockClient(handler),
  );
}

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> emptyProgress(int id, String code) => {
  'child_id': id,
  'participant_code': code,
  'total_assessments': 0,
  'completed_assessments': 0,
  'in_progress_assessments': 0,
  'results_available': 0,
  'assessment_history': [],
};

void useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Starts the app and waits past the opening screen.
Future<void> pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(const MyApp());
  await tester.pump(SplashScreen.duration);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    // Not a new device: the introduction has its own test.
    FlutterSecureStorage.setMockInitialValues({
      'intelliscreen_intro_seen': 'yes',
    });
    AuthSession.instance.signOut();
    childrenStore.clear();
  });

  testWidgets('opening screen shows the name, then the sign-in screen', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('INTELLISCREEN'), findsOneWidget);
    expect(find.text('Screening & Progress Monitoring Tool'), findsOneWidget);
    expect(find.text('Sign In'), findsNothing);

    await tester.pump(SplashScreen.duration);
    await tester.pumpAndSettle();
    expect(find.text('Sign In'), findsOneWidget);
  });

  testWidgets('sign-in screen offers sign in and account creation', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('INTELLISCREEN'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('New here? Create an account'), findsOneWidget);
    expect(
      find.byType(TextFormField),
      findsNWidgets(2),
    ); // email and password only
  });

  testWidgets('create account validates and then opens the dashboard', (
    tester,
  ) async {
    late Map<String, dynamic> sent;
    useBackend((request) async {
      if (request.url.path.endsWith('/auth/register')) {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return jsonResponse({
          'access_token': 't',
          'token_type': 'bearer',
          'expires_in': 43200,
          'user': {
            'id': 3,
            'email': sent['email'],
            'role': sent['role'],
            'full_name': sent['full_name'],
          },
        }, 201);
      }
      if (request.url.path.endsWith('/children/')) return jsonResponse([]);
      return jsonResponse({}, 404);
    });
    useTallView(tester);
    await pumpApp(tester);
    await tester.tap(find.text('New here? Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Create Account'), findsWidgets);

    // Nothing filled in: every required field explains itself.
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter your full name'), findsOneWidget);
    expect(find.text('Please choose Parent or Assessor'), findsOneWidget);
    expect(find.text('Please enter a valid email address'), findsOneWidget);
    expect(find.text('Password must be at least 8 characters'), findsOneWidget);

    await tester.tap(find.text('Assessor'));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Asha Menon');
    await tester.enterText(fields.at(1), 'asha@example.com');
    await tester.enterText(fields.at(2), '12');
    await tester.enterText(fields.at(3), 'safePassword123');
    await tester.enterText(fields.at(4), 'different123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter a valid phone number'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);

    await tester.enterText(fields.at(2), '+91 98765 43210');
    await tester.enterText(fields.at(4), 'safePassword123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.pumpAndSettle();

    expect(sent, {
      'full_name': 'Asha Menon',
      'email': 'asha@example.com',
      'password': 'safePassword123',
      'role': 'assessor',
      'phone': '+91 98765 43210',
    });
    expect(find.text('Screening Dashboard'), findsOneWidget);
    // An assessor starts on the list of children.
    expect(find.text('Use invitation'), findsOneWidget);
  });

  testWidgets('the bottom bar switches between separate screens', (
    tester,
  ) async {
    useBackend((_) async => jsonResponse([]));
    AuthSession.instance.signIn(
      't',
      const AuthUser(id: 1, email: 'a@b.co', role: 'parent'),
    );
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: DashboardScreen(role: UserRole.parent, email: 'a@b.co'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add your child'), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(4));

    for (final (tab, content) in [
      ('Adaptive', 'Add a child first. Their tests then appear here.'),
      ('Progress', 'Progress &'),
      ('Profile', 'a@b.co'),
      ('Home', 'Add your child'),
    ]) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      expect(find.text(content), findsWidgets);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid credentials keep the user on the sign-in screen', (
    tester,
  ) async {
    useBackend(
      (_) async => jsonResponse({'detail': 'Invalid email or password'}, 401),
    );
    useTallView(tester);
    await pumpApp(tester);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'parent@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'wrongPassword');
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid email or password'), findsOneWidget);
    expect(find.text('Screening Dashboard'), findsNothing);
    expect(AuthSession.instance.isAuthenticated, isFalse);
  });

  testWidgets(
    'children screen lists backend profiles and offers an invitation',
    (tester) async {
      AuthSession.instance.signIn(
        't',
        const AuthUser(id: 1, email: 'a@b.co', role: 'parent'),
      );
      final ids = {'demo-1': 21, 'demo-2': 22, 'demo-3': 23, 'demo-4': 24};
      useBackend((request) async {
        expect(request.headers['Authorization'], 'Bearer t');
        if (request.url.path.endsWith('/children/')) {
          return jsonResponse([
            for (final entry in ids.entries)
              {
                'id': entry.value,
                'participant_code': entry.key,
                'age_years': 6,
                'is_demo': true,
              },
          ]);
        }
        if (request.url.path.endsWith('/adaptive')) return jsonResponse([]);
        final id = int.parse(request.url.pathSegments.last);
        final code = ids.entries.firstWhere((entry) => entry.value == id).key;
        return jsonResponse(emptyProgress(id, code));
      });

      useTallView(tester);
      await childrenStore.load();
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ChildrenScreen())),
      );
      await tester.pumpAndSettle();

      for (final name in ['Leo M.', 'Maya S.', 'Sam T.', 'Zoe K.']) {
        expect(find.textContaining(name), findsOneWidget);
      }
      expect(find.text('Not started  4'), findsOneWidget);
      expect(find.textContaining('\nNot started'), findsNWidgets(4));
      expect(find.textContaining('Backend Profiles'), findsNothing);
      expect(find.text('Use invitation'), findsOneWidget);
      expect(childrenStore.children.map((c) => c.backendId), [21, 22, 23, 24]);
    },
  );

  testWidgets(
    'children screen shows an error with retry when the backend is down',
    (tester) async {
      AuthSession.instance.signIn(
        't',
        const AuthUser(id: 1, email: 'a@b.co', role: 'parent'),
      );
      var calls = 0;
      useBackend((request) async {
        calls++;
        throw http.ClientException('Connection refused');
      });

      await childrenStore.load();
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ChildrenScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load the children'), findsOneWidget);
      expect(
        find.textContaining('Cannot reach the INTELLISCREEN server'),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(calls, 2);
    },
  );
}
