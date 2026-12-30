import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/screens/assessment_workflow_screen.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/services/photo_picker.dart';
import 'package:frontend/theme/app_theme.dart';
import 'package:frontend/widgets/celebration.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const tinyPicture =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

class _FakePicker extends PhotoPicker {
  final camera = <bool>[];

  @override
  Future<String?> pick({required bool camera}) async {
    this.camera.add(camera);
    final folder = Directory.systemTemp.createTempSync('photo-');
    final file = File('${folder.path}/p.png')
      ..writeAsBytesSync(base64Decode(tinyPicture));
    return file.path;
  }
}

/// Every button of the assessment screens, against a small in-memory server.
/// Runs on a small phone with large text, so nothing may overflow either.
void main() {
  var uploads = 0;
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, Object?>? assessment;
  late Map<String, String> statuses;
  late Map<String, Map<String, Object?>> answers;
  late Map<String, String> photos;
  late _FakePicker picker;

  Map<String, Object?> body() => {
    ...assessment!,
    'activities': [
      for (final entry in statuses.entries)
        {'activity_key': entry.key, 'status': entry.value},
    ],
  };

  setUp(() {
    assessment = null;
    statuses = {};
    answers = {};
    photos = {};
    PhotoPicker.shared = picker = _FakePicker();
    FlutterSecureStorage.setMockInitialValues({});
    final documents = Directory.systemTemp.createTempSync('flow-').path;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => documents,
        );
    AuthSession.instance.signIn(
      't',
      const AuthUser(id: 1, email: 'a@b.co', role: 'parent'),
    );
    final content = jsonDecode(
      File('test/session1_8_10.json').readAsStringSync(),
    );
    ApiClient.shared = ApiClient(
      baseUrl: 'http://test.local/api/v1',
      httpClient: MockClient((request) async {
        final parts = request.url.pathSegments;
        final path = request.url.path;
        final upload = path.contains('/photos/') && request.method == 'PUT';
        final sent = upload || request.body.isEmpty
            ? const <String, Object?>{}
            : jsonDecode(request.body) as Map<String, Object?>;
        Object? reply = <Object>[];
        if (path.endsWith('/assessments/') && request.method == 'POST') {
          assessment = {
            'id': 11,
            'child_id': 1,
            'assessment_type': 'screening',
            'status': 'in_progress',
            'age_group': sent['age_group'],
            'session': sent['session'],
            'created_at': '2026-12-17T10:00:00Z',
          };
          reply = body();
        } else if (path.contains('/photos/')) {
          final item = parts.last;
          if (upload) photos[item] = 'version ${++uploads}';
          if (request.method == 'DELETE') photos.remove(item);
          reply = {
            'item_id': item,
            'updated_at': photos[item],
            'jpeg_base64': tinyPicture,
          };
        } else if (path.endsWith('/content')) {
          reply = content;
        } else if (parts.contains('activities')) {
          statuses[parts.last] = sent['status']! as String;
          reply = {'status': sent['status']};
        } else if (parts.contains('responses') && request.method == 'PUT') {
          answers[parts.last] = sent;
          reply = {
            ...sent,
            'item_id': parts.last,
            'activity_key': parts.last.startsWith('HW')
                ? 'handwriting'
                : 'phonological',
            if (sent['response'] != null) 'mark': 'correct',
          };
        } else if (path.endsWith('/status')) {
          assessment!['status'] = sent['status'];
          reply = body();
        } else if (path.contains('/progress/')) {
          reply = {
            'child_id': 1,
            'participant_code': 'P-1',
            'total_assessments': 0,
            'completed_assessments': 0,
            'in_progress_assessments': 0,
            'results_available': 0,
            'assessment_history': <Object>[],
          };
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(reply)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> open(
    WidgetTester tester, {
    int? age = 9,
    bool photoConsent = true,
  }) async {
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
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: 1.3,
          maxScaleFactor: 1.3,
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AssessmentWorkflowScreen(
                  child: ChildRecord(
                    backendId: 1,
                    participantCode: 'P-1',
                    name: 'Anu',
                    age: age,
                    grade: 'Grade 4',
                    gender: 'x',
                    isDemoRecord: false,
                    photoConsentAt: photoConsent ? DateTime(2026) : null,
                  ),
                ),
              ),
            ),
            child: const Text('PROFILE'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('PROFILE'));
    await settle(tester);
  }

  /// Past a module's title and guide, to its questions.
  Future<void> openModule(WidgetTester tester, String title) async {
    await tap(tester, find.text(title));
    if (title == 'Handwriting') return;
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    while (find.text('Show Questions').evaluate().isEmpty) {
      await tap(tester, find.text('Next'));
    }
    await tap(tester, find.text('Show Questions'));
  }

  testWidgets('a whole session: start, time, mark, skip, resume, complete', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Choose the session'), findsOneWidget);
    await tap(tester, find.text('Start Assessment'));
    expect(assessment!['age_group'], '8-10');
    expect(assessment!['session'], 'S01');
    await tester.pump(const Duration(seconds: 5)); // the "started" message
    await settle(tester);

    // Handwriting: each task is timed, then photographed before the next one.
    await tap(tester, find.text('Start activity'));
    expect(find.text('Step 1 of 6'), findsOneWidget);
    Future<void> takePhoto() async {
      expect(find.text('No photo yet'), findsOneWidget);
      await tap(tester, find.text('Take photo'));
      await settle(tester); // the upload, then loading the picture
      expect(find.byType(Image), findsOneWidget);
    }

    for (var task = 0; task < 2; task++) {
      await tap(tester, find.text('Show Question'));
      await tap(tester, find.text('Start'));
      await tap(tester, find.text('Stop & Save'));
      expect(find.textContaining('Saved time:'), findsOneWidget);
      await tap(tester, find.text('Back'));
      await tap(tester, find.text('Show Question'));
      await tap(tester, find.text('Next'));
      if (task == 0) {
        expect(
          find.textContaining('before proceeding to the next task'),
          findsOneWidget,
        );
        // Nothing happens until the photo is there.
        await tap(tester, find.text('Photo required'));
        expect(find.text('Step 3 of 6'), findsOneWidget);
        await takePhoto();
        expect(photos, hasLength(1));
        await tap(tester, find.text('Next Task'));
        expect(find.text('Step 4 of 6'), findsOneWidget);
      }
    }
    expect(answers, hasLength(2));

    // The last photo: take, enlarge, replace, delete.
    expect(find.text('Step 6 of 6'), findsOneWidget);
    await takePhoto();
    expect(photos, hasLength(2));
    expect(picker.camera, [true, true]);
    await tap(tester, find.byType(Image));
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    await tap(tester, find.text('Gallery'));
    expect(picker.camera.last, isFalse);
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Keep Photo'));
    expect(photos, hasLength(2));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Delete Photo'));
    expect(photos, hasLength(1));
    expect(find.text('No photo yet'), findsOneWidget);
    expect(find.text('Mark Module Completed'), findsNothing);
    await takePhoto();
    await tap(tester, find.text('Mark Module Completed'));
    expect(statuses['handwriting'], 'completed');
    expect(find.text('Well done!'), findsOneWidget);
    expect(find.textContaining('Next: Reading'), findsOneWidget);

    // Reading opens from there: skip, resume, then skip again.
    await tap(tester, find.text('Next module'));
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(find.text('Well done!'), findsNothing);
    for (var i = 0; i < 9; i++) {
      final guide = find.text('Next').hitTestable();
      if (guide.evaluate().isEmpty) break;
      await tap(tester, guide);
    }
    await tap(tester, find.text('Show Questions'));
    expect(find.text('Start Recording'), findsOneWidget);
    Future<void> skip() async {
      await tap(tester, find.text('Skip Module'));
      await tap(tester, find.text('Skip Module').last);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
    }

    await skip();
    expect(statuses['reading'], 'skipped');
    expect(find.text('Well done!'), findsNothing);
    await tap(tester, find.text('Resume Module'));
    expect(statuses['reading'], 'in_progress');
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    await skip();
    await tap(tester, find.byTooltip('Return to Assessment Activities'));
    expect(find.text('2 of 5 modules'), findsOneWidget);

    // Phonological: every question can be marked, with remarks.
    await openModule(tester, 'Phonological Awareness');
    for (var i = 1; i <= 8; i++) {
      expect(find.text('Question $i of 8'), findsOneWidget);
      final option = find.textContaining('A: ');
      if (option.hitTestable().evaluate().isEmpty &&
          find.text('Correct').hitTestable().evaluate().isEmpty) {
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -250),
        );
        await settle(tester);
      }
      await tap(
        tester,
        option.evaluate().isNotEmpty ? option.first : find.text('Correct'),
      );
      if (i == 1) {
        await tester.enterText(find.byType(TextField), 'quick');
        await settle(tester);
        await tap(tester, find.text('Save remarks'));
      }
      if (i < 8) await tap(tester, find.text('Next'));
    }
    expect(answers, hasLength(10));
    expect(answers.values.where((a) => a['remarks'] == 'quick'), hasLength(1));
    await tap(tester, find.text('Mark Module Completed'));
    expect(statuses['phonological'], 'completed');
    await tap(tester, find.text('All modules'));

    for (final title in [
      'Rapid Automatized Naming (RAN)',
      'Memory (Digit Recall)',
    ]) {
      await openModule(tester, title);
      if (title.startsWith('Rapid')) {
        expect(find.text('Start (Timer + Recording)'), findsOneWidget);
      } else {
        // Memory: the numbers the child said are typed; nothing is recorded.
        expect(find.text('Start Recording'), findsNothing);
        expect(
          find.text('0 of 10 sequences entered. All entries saved'),
          findsOneWidget,
        );
        const first = 'MEM_8-10_S01_L1_T1';
        for (var level = 1; level <= 4; level++) {
          expect(find.text('Level $level of 4'), findsOneWidget);
          final trials = level <= 2 ? 3 : 2;
          expect(find.byType(TextField), findsNWidgets(trials));
          for (var t = 0; t < trials; t++) {
            final field = find.byType(TextField).at(t);
            await tester.ensureVisible(field);
            await tester.enterText(field, '4a 8-2');
            await settle(tester);
          }
          if (level == 1) {
            expect(answers[first], {'response': '482'});
            await tap(tester, find.text('No answer').first);
            expect(answers[first], {'mark': 'not_attempted'});
            expect(find.text('482'), findsNWidgets(2));
            await tester.enterText(find.byType(TextField).first, '48');
            await settle(tester);
            await tester.enterText(find.byType(TextField).first, '');
            await settle(tester);
            expect(answers[first], isEmpty, reason: 'cleared');
            expect(find.textContaining('2 of 10'), findsOneWidget);
            await tester.enterText(find.byType(TextField).first, '842');
            await settle(tester);
            expect(answers[first], {'response': '842'});
          }
          if (level < 4) await tap(tester, find.text('Next'));
        }
        expect(find.textContaining('10 of 10'), findsOneWidget);
      }
      await tap(tester, find.text('Mark Module Completed'));
      await tap(
        tester,
        find.text(
          title.startsWith('Rapid') ? 'All modules' : 'Finish the assessment',
        ),
      );
    }
    expect(find.text('5 of 5 modules'), findsOneWidget);
    await tap(tester, find.text('Complete & Save Screening Session'));
    expect(assessment!['status'], 'completed');
    expect(find.byType(BigCelebrationScreen), findsOneWidget);
    await tap(tester, find.text('Finish'));
    expect(find.text('PROFILE'), findsOneWidget);
  });

  testWidgets('without photo consent handwriting goes on without photos', (
    tester,
  ) async {
    await open(tester, photoConsent: false);
    await tap(tester, find.text('Start Assessment'));
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await tap(tester, find.text('Start activity'));
    await tap(tester, find.text('Show Question'));
    await tap(tester, find.text('Next'));
    expect(find.textContaining('has not consented'), findsOneWidget);
    expect(find.text('Take photo'), findsNothing);
    await tap(tester, find.text('Next Task'));
    await tap(tester, find.text('Show Question'));
    await tap(tester, find.text('Next'));
    expect(find.text('Take photo'), findsNothing);
    await tap(tester, find.text('Mark Module Completed'));
    expect(statuses['handwriting'], 'completed');
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
  });

  testWidgets('without an age the group is asked; cancel and return work', (
    tester,
  ) async {
    await open(tester, age: null);
    await tap(tester, find.text('Start Assessment'));
    expect(find.text('Choose the age group'), findsOneWidget);
    await tap(tester, find.text('Ages 5–7'));
    expect(assessment!['age_group'], '5-7');

    await tap(tester, find.byTooltip('Cancel Assessment'));
    await tap(tester, find.text('Keep Assessment'));
    expect(assessment!['status'], 'in_progress');
    await tap(tester, find.byTooltip('Cancel Assessment'));
    await tap(tester, find.text('Cancel Assessment'));
    expect(assessment!['status'], 'cancelled');

    await tap(tester, find.text('Return to Child Profile'));
    expect(find.text('PROFILE'), findsOneWidget);
  });
}
