// The Profile tab: account details, password, help and signing out.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/models/user_role.dart';
import 'package:frontend/screens/onboarding_screen.dart';
import 'package:frontend/screens/profile_screen.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:frontend/widgets/celebration.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _shots = String.fromEnvironment('OUT');

void main() {
  final sent = <String, Map<String, dynamic>>{};

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    childrenStore.clear();
    sent.clear();
    ApiClient.shared = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        if (request.method != 'PUT') return http.Response('[]', 200);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        sent[path.split('/').last] = body;
        if (path.endsWith('/password')) {
          return body['current_password'] == 'rightPassword'
              ? http.Response('{"changed":true}', 200)
              : http.Response(
                  '{"detail":"The current password is not correct"}',
                  403,
                );
        }
        return http.Response(
          jsonEncode({
            'id': 1,
            'email': 'anu.mathew@example.com',
            'role': 'parent',
            ...body,
          }),
          200,
        );
      }),
    );
  });

  Future<void> shot(String name) async {
    if (_shots.isEmpty) return;
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_shots/$name.png'),
    );
  }

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () =>
          (FontLoader('Lexend')..addFont(
                Future.value(
                  ByteData.sublistView(
                    File('assets/fonts/Lexend.ttf').readAsBytesSync(),
                  ),
                ),
              ))
              .load(),
    );
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: page));
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester, {
    UserRole role = UserRole.parent,
    bool google = false,
  }) async {
    AuthSession.instance.signIn(
      't',
      AuthUser(
        id: 1,
        email: 'anu.mathew@example.com',
        role: role.name,
        fullName: 'Anu Mathew',
        usesGoogle: google,
      ),
    );
    await show(
      tester,
      DashboardScreen(role: role, email: 'anu.mathew@example.com'),
    );
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      120,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  test('the version is the one in pubspec.yaml', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains(
        RegExp('^version: ${RegExp.escape(appVersion)}\\+', multiLine: true),
      ),
    );
  });

  testWidgets('name and phone are edited and shown', (tester) async {
    await open(tester);
    expect(find.text('AM'), findsOneWidget);
    await shot('1');
    await tap(tester, 'Edit profile');
    await shot('2');
    await tester.enterText(find.byType(TextFormField).first, 'A');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your full name'), findsOneWidget);
    expect(sent, isEmpty);
    await tester.enterText(find.byType(TextFormField).first, 'Anu Joseph');
    await tester.enterText(find.byType(TextFormField).last, '98765 43210');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(sent['me'], {'full_name': 'Anu Joseph', 'phone': '98765 43210'});
    // The page had scrolled down to the button.
    await tester.drag(
      find.byType(ListView).hitTestable(),
      const Offset(0, 400),
    );
    await tester.pumpAndSettle();
    expect(find.text('Anu Joseph'), findsWidgets);
    expect(find.text('AJ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the password is changed only with the current one', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, 'Change password');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'wrongPassword');
    await tester.enterText(fields.at(1), 'newPassword1');
    await tester.enterText(fields.at(2), 'newPassword2');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('The two passwords are different'), findsOneWidget);
    await tester.enterText(fields.at(2), 'newPassword1');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('The current password is not correct'), findsOneWidget);
    expect(AuthSession.instance.isAuthenticated, isTrue);
    await tester.enterText(fields.at(0), 'rightPassword');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Your password was changed.'), findsOneWidget);
  });

  testWidgets('an assessor with Google sees only what applies', (tester) async {
    await open(tester, role: UserRole.assessor, google: true);
    expect(find.text('Signed in with Google'), findsOneWidget);
    expect(find.text('Change password'), findsNothing);
    await tap(tester, 'Show the introduction');
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.tap(find.text('Skip').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.text('Delete child profile'), findsNothing);
    await tap(tester, 'Sign Out');
    await shot('3');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsOneWidget);
  });

  testWidgets('a finished module leads to the next one', (tester) async {
    var opened = false;
    await show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ModuleDoneScreen(
                title: 'Handwriting',
                next: 'Reading',
                onNext: () => opened = true,
              ),
            ),
          ),
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await shot('4');
    await tester.tap(find.text('Next module'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(find.byType(ModuleDoneScreen), findsNothing);
  });
}
