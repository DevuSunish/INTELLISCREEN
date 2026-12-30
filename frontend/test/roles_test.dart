import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/screens/child_profile_screen.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/services/child_api_service.dart';
import 'package:frontend/services/child_names.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUp(() {
    childrenStore.clear();
    AuthSession.instance.signIn(
      't',
      const AuthUser(id: 1, email: 'a@b.co', role: 'parent'),
    );
    ApiClient.shared = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      httpClient: MockClient((request) async {
        final body = request.url.path.endsWith('/assessors')
            ? <Object>[]
            : {
                'child_id': 1,
                'participant_code': 'P-01',
                'total_assessments': 0,
                'completed_assessments': 0,
                'in_progress_assessments': 0,
                'results_available': 0,
                'assessment_history': <Object>[],
              };
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  Future<void> open(WidgetTester tester, {required bool isOwner}) async {
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ChildProfileScreen(
          child: ChildRecord(
            backendId: 1,
            participantCode: 'P-01',
            name: 'P-01',
            grade: 'Grade 1',
            gender: 'Not recorded',
            isDemoRecord: false,
            isOwner: isOwner,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a parent can screen and share the child', (tester) async {
    await open(tester, isOwner: true);
    expect(find.text('Invite assessor'), findsOneWidget);
    expect(find.text('Privacy and consent'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(3));
    expect(find.text('New Assessment'), findsOneWidget);

    // The report is with the child's progress.
    await tester.tap(find.text('Progress & Report'));
    await tester.pumpAndSettle();
    expect(find.text('Share PDF report'), findsOneWidget);
  });

  testWidgets('an assessor screens and cannot share or delete', (tester) async {
    await open(tester, isOwner: false);
    expect(find.text('New Assessment'), findsOneWidget);
    expect(find.text('Invite assessor'), findsNothing);
    expect(find.text('Privacy and consent'), findsNothing);
    await tester.tap(find.text('Progress & Report'));
    await tester.pumpAndSettle();
    expect(find.text('Share PDF report'), findsNothing);
    expect(find.textContaining('Only the parent'), findsOneWidget);
  });

  test('the name travels in the link but the code stays readable', () {
    const code = 'abcDEF123_-abcDEF123_-ab';
    const link = 'intelliscreen://invite/$code';
    final shared = linkWithName(link, 'Anu Mathew');
    expect(inviteCodeFrom(shared), code);
    expect(nameFromLink(shared), 'Anu Mathew');
    expect(linkWithName(link, null), link);
    expect(nameFromLink(link), isNull);
  });

  test('an invitation code is read from a link, a message or alone', () {
    const code = 'abcDEF123_-abcDEF123_-ab';
    expect(inviteCodeFrom('intelliscreen://invite/$code'), code);
    expect(inviteCodeFrom('Here: intelliscreen://invite/$code thanks'), code);
    expect(inviteCodeFrom(' $code '), code);
    expect(inviteCodeFrom('hello'), isNull);
  });
}
