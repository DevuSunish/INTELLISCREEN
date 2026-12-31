import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/assessment_content.dart';
import 'package:frontend/models/child_record.dart';
import 'package:frontend/screens/assessment_modules.dart';
import 'package:frontend/services/api_client.dart';
import 'package:frontend/services/audio_recorder.dart';
import 'package:frontend/state/assessment_controller.dart';
import 'package:frontend/theme/app_theme.dart';

class _Microphone extends AudioRecorder {
  static int started = 0;

  @override
  Future<void> start(String name) async => started++;

  @override
  Future<String> stop() async => 'attempt-$started.wav';

  @override
  Future<void> discard() async {}
}

class _Controller extends AssessmentController {
  _Controller()
    : super(
        child: const ChildRecord(
          backendId: 1,
          participantCode: 'P-1',
          name: 'P-1',
          grade: 'g',
          gender: 'x',
        ),
      );

  final times = <String, int>{};
  final files = <String>[];
  bool fails = false;
  bool offline = false;

  @override
  bool canRecord(String activityKey) => true;

  @override
  SavedResponse? responseFor(String itemId) => times[itemId] == null
      ? null
      : SavedResponse(
          itemId: itemId,
          activityKey: 'x',
          durationMs: times[itemId],
        );

  @override
  SavedRecording? recordingFor(String activityKey) => files.isEmpty || offline
      ? null
      : SavedRecording(
          activityKey: activityKey,
          sizeBytes: 2048,
          updatedAt: files.last,
          transcript: const [],
        );

  @override
  Future<void> saveResponse(
    String itemId, {
    String? response,
    ItemMark? mark,
    String? remarks,
    int? durationMs,
  }) async {
    if (fails) throw const ApiException('Server error', statusCode: 500);
    times[itemId] = durationMs!;
  }

  @override
  Future<void> uploadRecording(String activityKey, String filePath) async {
    if (fails) throw const ApiException('Server error', statusCode: 500);
    files.add(filePath);
  }
}

/// Stop, then try again: the same on every timed or recorded task.
void main() {
  final content = AssessmentContent.fromJson(
    (jsonDecode(File('test/session2.json').readAsStringSync())
            as Map<String, dynamic>)['8-10']
        as Map<String, dynamic>,
  );

  setUp(() {
    _Microphone.started = 0;
    AudioRecorder.create = _Microphone.new;
  });
  tearDown(() => AudioRecorder.create = AudioRecorder.new);

  Future<void> open(
    WidgetTester tester,
    _Controller controller,
    String id,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: ModulePages(
          controller: controller,
          activity: ScreeningActivities.all.firstWhere((a) => a.id == id),
          content: content,
        ),
      ),
    );
    final show = find.textContaining('Show Question');
    while (show.evaluate().isEmpty) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    await tester.tap(show);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  for (final (id, start) in [
    ('handwriting', 'Start'),
    ('reading', 'Start Recording'),
    ('ran', 'Start Recording'),
  ]) {
    int attempts(_Controller c) =>
        id == 'handwriting' ? c.times.length : c.files.length;

    testWidgets('$id: stop, then keep or try again', (tester) async {
      final controller = _Controller();
      await open(tester, controller, id);
      expect(find.text('Try Again'), findsNothing);
      await tap(tester, start);
      // Two quick taps on Stop save once.
      await tester.tap(find.text('Stop & Save'));
      await tester.tap(find.text('Stop & Save'));
      await tester.pumpAndSettle();
      expect(attempts(controller), 1);
      expect(find.text(start), findsNothing);
      expect(find.textContaining('Saved'), findsWidgets);

      await tap(tester, 'Try Again');
      await tap(tester, 'Keep the last one');
      expect(find.text('Stop & Save'), findsNothing);
      await tap(tester, 'Try Again');
      await tap(tester, 'Yes, try again');
      await tap(tester, 'Stop & Save');
      await tester.pumpAndSettle();
      expect(find.text('Try Again'), findsOneWidget);
      if (id != 'handwriting') {
        expect(controller.files, ['attempt-1.wav', 'attempt-2.wav']);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('$id: a failed save can be sent again', (tester) async {
      final controller = _Controller()..fails = true;
      await open(tester, controller, id);
      await tap(tester, start);
      await tap(tester, 'Stop & Save');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Try Again'), findsOneWidget);
      expect(attempts(controller), 0);
      controller.fails = false;
      await tester.tap(find.textContaining('Not saved. Save'));
      await tester.pumpAndSettle();
      expect(attempts(controller), 1);
      expect(find.textContaining('Not saved. Save'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without internet the kept recording is mentioned', (
    tester,
  ) async {
    await open(tester, _Controller()..offline = true, 'reading');
    await tap(tester, 'Start Recording');
    await tap(tester, 'Stop & Save');
    await tester.pumpAndSettle();
    expect(find.textContaining('kept on this device'), findsOneWidget);
    expect(find.text('Try Again'), findsOneWidget);
  });
}
