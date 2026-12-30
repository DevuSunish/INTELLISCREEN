// Home and Progress for one child and for several, on a small phone.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/models/user_role.dart';
import 'package:frontend/screens/assessment_workflow_screen.dart';
import 'package:frontend/screens/child_profile_screen.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late int count;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    childrenStore.clear();
    AuthSession.instance.signIn(
      't',
      const AuthUser(id: 1, email: 'a@b.co', role: 'parent'),
    );
    ApiClient.shared = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        Object reply = <Object>[];
        if (path.endsWith('/children/')) {
          reply = [
            for (var id = 1; id <= count; id++)
              {
                'id': id,
                'participant_code': 'P-$id',
                'age_years': 9,
                'grade': 'Grade 4',
                'is_demo': false,
                'is_owner': true,
              },
          ];
        } else if (path.contains('/progress/')) {
          final id = int.parse(request.url.pathSegments.last);
          // The first child has one open and one finished screening.
          final seen = id == 1;
          reply = {
            'child_id': id,
            'participant_code': 'P-$id',
            'total_assessments': seen ? 2 : 0,
            'completed_assessments': seen ? 1 : 0,
            'in_progress_assessments': seen ? 1 : 0,
            'results_available': 0,
            'assessment_history': [
              if (seen)
                for (final (n, status) in ['in_progress', 'completed'].indexed)
                  {
                    'assessment_id': 20 + n,
                    'assessment_type': 'screening',
                    'assessment_status': status,
                    'age_group': '8-10',
                    'session': 'S01',
                    'assessment_date': '2026-12-${28 - n}T10:00:00Z',
                    'activities': <Object>[],
                  },
            ],
          };
        }
        return http.Response(jsonEncode(reply), 200);
      }),
    );
  });

  Future<void> open(WidgetTester tester, UserRole role) async {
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
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: DashboardScreen(role: role, email: 'a@b.co'),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('one child: screening starts from Home', (tester) async {
    count = 1;
    await open(tester, UserRole.parent);
    expect(find.text('Your child'), findsOneWidget);
    expect(find.text('Add child'), findsOneWidget);
    expect(find.textContaining('See all'), findsNothing);

    await tester.tap(find.text('P-1'));
    await tester.pumpAndSettle();
    expect(find.byType(ChildProfileScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(ChildProfileScreen))).pop();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Continue Assessment'));
    await tester.tap(find.text('Continue Assessment'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AssessmentWorkflowScreen), findsOneWidget);
  });

  testWidgets('several children: a list, and one chosen in Progress', (
    tester,
  ) async {
    count = 6;
    await open(tester, UserRole.assessor);
    expect(find.text('Children'), findsOneWidget);
    expect(find.text('Use invitation'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('See all 6 children'), 200);
    await tester.tap(find.text('See all 6 children'));
    await tester.pumpAndSettle();
    expect(find.text('Child Profiles'), findsOneWidget);
    await tester.tap(find.byTooltip('Return to Dashboard'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNWidgets(6));
    expect(find.text('1 completed'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Tap to see answers'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(RefreshIndicator),
            matching: find.byType(Scrollable),
          )
          .hitTestable()
          .first,
    );
    expect(find.text('Tap to see answers so far'), findsOneWidget);
    await tester.drag(
      find.text('Tap to see answers so far'),
      const Offset(0, 2000),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'P-2'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'P-2'));
    await tester.pumpAndSettle();
    expect(find.text('0 completed'), findsOneWidget);
    expect(find.textContaining('No screenings yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the three tabs fit sideways and with large text', (
    tester,
  ) async {
    count = 2;
    await open(tester, UserRole.parent);
    for (final (size, scale) in [
      (const Size(1280, 720), 1.0),
      (const Size(720, 1280), 1.6),
    ]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final tab in ['Progress', 'Profile', 'Home']) {
        await tester.tap(find.widgetWithText(NavigationDestination, tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$tab at $size');
      }
    }
  });
}
