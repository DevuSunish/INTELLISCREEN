import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/handwriting_photo.dart';
import 'offline_banner.dart';
import '../widgets/reading_words.dart';
import '../services/photo_picker.dart';
import '../theme/app_colors.dart';
import '../widgets/fit_whole.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import '../models/child_record.dart';
import '../services/api_client.dart';
import '../services/audio_recorder.dart';
import '../state/assessment_controller.dart';

const _ink = AppColors.textHeading;
const _muted = AppColors.textMuted;
const _teal = AppColors.primaryBtn;
const _red = AppColors.navy;

void _showError(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      backgroundColor: _red,
      behavior: SnackBarBehavior.floating,
      content: Text(message),
    ),
  );
}

/// The protocol content and recording controls of one module.
class ModuleContent extends StatelessWidget {
  final AssessmentController controller;
  final String activityKey;
  final AssessmentContent content;

  const ModuleContent({
    super.key,
    required this.controller,
    required this.activityKey,
    required this.content,
  });

  @override
  Widget build(BuildContext context) {
    switch (activityKey) {
      case 'reading':
        return _ReadingModule(controller: controller, reading: content.reading);
      case 'phonological':
        return _PhonologicalModule(
          controller: controller,
          sections: content.phonological,
        );
      case 'ran':
        return _RanModule(controller: controller, ran: content.ran);
      case 'memory':
        return _MemoryModule(controller: controller, content: content);
    }
    return const SizedBox.shrink();
  }
}

// --- Shared building blocks ------------------------------------------------------

class _Panel extends StatelessWidget {
  final String title;
  final String? tag;
  final List<Widget> children;

  const _Panel({required this.title, this.tag, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: BorderRadius.circular(AppShapes.card),
        border: AppShapes.inkBorder,
        boxShadow: AppShapes.flatShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              if (tag != null) _Tag(tag!),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.surfaceSoft,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: _muted,
        ),
      ),
    );
  }
}

/// What the assessor reads aloud.
class _Script extends StatelessWidget {
  final String text;
  final String? note;
  const _Script(this.text, {this.note});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bgPage,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const InkChip(
            'Read aloud to the child',
            icon: Icons.campaign_outlined,
          ),
          const SizedBox(height: 8),
          Text(
            '"$text"',
            style: const TextStyle(
              fontSize: 16,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: _ink,
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(note!, style: const TextStyle(fontSize: 12.5, color: _muted)),
          ],
        ],
      ),
    );
  }
}

/// Text shown to the child, large and easy to read.
class _ChildText extends StatelessWidget {
  final String text;
  const _ChildText(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 24,
          height: 1.6,
          color: _ink,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _AssessorText extends StatelessWidget {
  final String label;
  final String text;
  const _AssessorText(this.label, this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: text),
          ],
        ),
        style: const TextStyle(
          fontSize: 14,
          height: 1.4,
          color: AppColors.textHeading,
        ),
      ),
    );
  }
}

String _elapsedLabel(Duration elapsed) {
  final minutes = elapsed.inMinutes.toString().padLeft(2, '0');
  final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
  final tenths = (elapsed.inMilliseconds % 1000) ~/ 100;
  return '$minutes:$seconds.$tenths';
}

/// Start/stop timing of a task, optionally with an audio recording.
///
/// With [timedItemId] the duration is saved as that item's response; with
/// [recordActivity] the microphone records between start and stop and the WAV
/// file is uploaded for that module. Stopping again replaces earlier data.
class _TimedRecorder extends StatefulWidget {
  final AssessmentController controller;
  final String activityKey;
  final String? timedItemId;
  final String? recordActivity;
  final String startLabel;

  /// Large time and a full-width button, for the full screens.
  final bool big;

  const _TimedRecorder({
    super.key,
    required this.controller,
    required this.activityKey,
    this.timedItemId,
    this.recordActivity,
    required this.startLabel,
    this.big = false,
  });

  @override
  State<_TimedRecorder> createState() => _TimedRecorderState();
}

class _TimedRecorderState extends State<_TimedRecorder> {
  final AudioRecorder _recorder = AudioRecorder();
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  bool _saving = false;

  /// A recording whose upload failed, kept for a retry.
  String? _pendingFile;
  int? _pendingDurationMs;

  AssessmentController get controller => widget.controller;

  /// Tells the full screen, which shows this same timer, to rebuild.
  final _changes = ValueNotifier(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _changes.value++;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _changes.dispose();
    _recorder.discard();
    super.dispose();
  }

  Future<void> _start() async {
    final hasData =
        (widget.timedItemId != null &&
            controller.responseFor(widget.timedItemId!)?.durationMs != null) ||
        (widget.recordActivity != null &&
            controller.recordingFor(widget.recordActivity!) != null);
    if (hasData) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Record again?'),
          content: const Text(
            'The saved timing and recording for this task will be replaced.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (replace != true) return;
    }

    if (widget.recordActivity != null) {
      try {
        await _recorder.start(widget.recordActivity!);
      } on AudioRecorderException catch (error) {
        if (mounted) _showError(context, error.message);
        return;
      }
    }
    _pendingFile = null;
    _stopwatch
      ..reset()
      ..start();
    _ticker = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => setState(() {}),
    );
    setState(() {});
  }

  Future<void> _stop() async {
    _stopwatch.stop();
    _ticker?.cancel();
    final durationMs = _stopwatch.elapsedMilliseconds;
    String? file;
    if (widget.recordActivity != null) {
      try {
        file = await _recorder.stop();
      } on AudioRecorderException catch (error) {
        if (mounted) _showError(context, error.message);
      }
    }
    await _save(durationMs, file);
  }

  Future<void> _save(int durationMs, String? file) async {
    setState(() => _saving = true);
    try {
      if (widget.timedItemId != null) {
        await controller.saveResponse(
          widget.timedItemId!,
          durationMs: durationMs,
        );
      }
      if (file != null) {
        await controller.uploadRecording(widget.recordActivity!, file);
      }
      _pendingFile = null;
    } on ApiException catch (error) {
      _pendingFile = file;
      _pendingDurationMs = durationMs;
      if (mounted) _showError(context, 'Could not save: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Opens [content] over the whole screen with this timer above it. A running
  /// timer goes on when it is opened or made small again.
  void openFullScreen(Widget content) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _FullScreenTask(recorder: this, content: content),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final running = _stopwatch.isRunning;
    final canStart = controller.canRecord(widget.activityKey) && !_saving;
    final savedDuration = widget.timedItemId == null
        ? null
        : controller.responseFor(widget.timedItemId!)?.durationMs;
    final savedRecording = widget.recordActivity == null
        ? null
        : controller.recordingFor(widget.recordActivity!);

    if (widget.big) {
      final time = Text(
        _elapsedLabel(_stopwatch.elapsed),
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w700,
          fontFeatures: [FontFeature.tabularFigures()],
          color: AppColors.navy,
        ),
      );
      final button = ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: running ? AppColors.navy : AppColors.primaryBtn,
          minimumSize: const Size.fromHeight(54),
        ),
        onPressed: _saving
            ? null
            : running
            ? _stop
            : canStart
            ? _start
            : null,
        icon: Icon(
          running ? Icons.stop_rounded : Icons.play_arrow_rounded,
          size: 28,
        ),
        label: Text(
          _saving
              ? 'Saving…'
              : running
              ? 'Stop & Save'
              : widget.startLabel,
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Upright, side by side: that leaves more room for the text.
          if (MediaQuery.orientationOf(context) == Orientation.portrait)
            Row(
              children: [
                Expanded(
                  child: FittedBox(fit: BoxFit.scaleDown, child: time),
                ),
                const SizedBox(width: 12),
                Expanded(child: button),
              ],
            )
          else ...[
            time,
            const SizedBox(height: 4),
            button,
          ],
          if (savedDuration != null) ...[
            const SizedBox(height: 10),
            Text(
              'Saved time: ${formatDuration(savedDuration)}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.navy,
              ),
            ),
          ],
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    running
                        ? Icons.fiber_manual_record_rounded
                        : Icons.timer_outlined,
                    color: running ? _red : _muted,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _elapsedLabel(_stopwatch.elapsed),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                      color: _ink,
                    ),
                  ),
                  if (running && widget.recordActivity != null) ...[
                    const SizedBox(width: 8),
                    const Text(
                      'Recording…',
                      style: TextStyle(fontSize: 14, color: _red),
                    ),
                  ],
                ],
              ),
              if (_saving)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (running)
                ElevatedButton.icon(
                  // The app theme makes buttons full width, which a Row cannot lay out.
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _red,
                    foregroundColor: AppColors.surfaceWhite,
                    minimumSize: const Size(0, 42),
                  ),
                  onPressed: _stop,
                  icon: const Icon(Icons.stop_rounded, size: 18),
                  label: const Text('Stop & Save'),
                )
              else
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: AppColors.surfaceWhite,
                    minimumSize: const Size(0, 42),
                  ),
                  onPressed: canStart ? _start : null,
                  icon: Icon(
                    widget.recordActivity != null
                        ? Icons.mic_rounded
                        : Icons.play_arrow_rounded,
                    size: 18,
                  ),
                  label: Text(widget.startLabel),
                ),
            ],
          ),
          if (_pendingFile != null && !running && !_saving) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _save(_pendingDurationMs!, _pendingFile),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry saving the recording'),
            ),
          ],
          if (savedDuration != null || savedRecording != null) ...[
            const SizedBox(height: 8),
            Text(
              [
                if (savedDuration != null)
                  'Saved time: ${formatDuration(savedDuration)}',
                if (savedRecording != null)
                  'Saved recording: '
                      '${savedRecording.durationMs == null ? '' : formatDuration(savedRecording.durationMs!)} '
                      '(${(savedRecording.sizeBytes / 1024).toStringAsFixed(0)} KB)',
              ].join('   •   '),
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.primaryBtn,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A task's text or grid over the whole screen: the time, Start or Stop, and a
/// button that makes it small again.
class _FullScreenTask extends StatelessWidget {
  const _FullScreenTask({required this.recorder, required this.content});

  final _TimedRecorderState recorder;
  final Widget content;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.cream,
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
            child: ValueListenableBuilder(
              valueListenable: recorder._changes,
              builder: (context, _, _) => _bar(context),
            ),
          ),
          const Divider(height: 2, thickness: 2, color: AppColors.border),
          Expanded(child: content),
        ],
      ),
    ),
  );

  Widget _bar(BuildContext context) {
    final running = recorder._stopwatch.isRunning;
    final saving = recorder._saving;
    final canStart = recorder.controller.canRecord(recorder.widget.activityKey);
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _elapsedLabel(recorder._stopwatch.elapsed),
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
                color: AppColors.navy,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: running ? AppColors.navy : AppColors.primaryBtn,
            minimumSize: const Size(0, 48),
          ),
          onPressed: saving
              ? null
              : running
              ? () async {
                  await recorder._stop();
                  // Back to the page with the saved time and the next step.
                  if (context.mounted) Navigator.of(context).pop();
                }
              : canStart
              ? recorder._start
              : null,
          icon: Icon(
            running ? Icons.stop_rounded : Icons.play_arrow_rounded,
            size: 24,
          ),
          label: Text(
            saving
                ? 'Saving…'
                : running
                ? 'Stop'
                : 'Start',
          ),
        ),
        IconButton(
          tooltip: 'Minimize',
          icon: const Icon(
            Icons.close_fullscreen_rounded,
            color: AppColors.navy,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// All of a text at once, as large as the screen allows.
class _LargeText extends StatelessWidget {
  const _LargeText(this.text, {this.note, this.largest = 57});

  final String text;

  /// The biggest letters, for a short text.
  final double largest;

  /// A line for the adult above the text.
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (note != null) ...[
          InkChip(note!, color: AppColors.lavender),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: FitWhole(
            largest: largest / 22,
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 22,
                height: 1.45,
                fontWeight: FontWeight.w500,
                color: AppColors.navy,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Opens [full] over the whole screen when [child] is touched, with a small
/// button in the corner that says so.
class _Enlargeable extends StatelessWidget {
  const _Enlargeable({
    required this.recorder,
    required this.full,
    required this.child,
  });

  final GlobalKey<_TimedRecorderState> recorder;
  final Widget full;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    void open() => recorder.currentState?.openFullScreen(full);
    return GestureDetector(
      onTap: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: open,
              icon: const Icon(Icons.open_in_full_rounded, size: 18),
              label: const Text('Full screen'),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

// --- Modules ---------------------------------------------------------------------

/// Shows one [steps] entry at a time, with Back and Next.
class _Steps extends StatefulWidget {
  final String label;
  final List<Widget> steps;

  const _Steps({required this.label, required this.steps});

  @override
  State<_Steps> createState() => _StepsState();
}

class _StepsState extends State<_Steps> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final count = widget.steps.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaginationDots(count: count, page: _step),
        const SizedBox(height: 8),
        Text(
          '${widget.label} ${_step + 1} of $count',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600, color: _muted),
        ),
        const SizedBox(height: 8),
        // Every step stays built, so typed remarks and running timers survive.
        for (var i = 0; i < count; i++)
          Offstage(offstage: i != _step, child: widget.steps[i]),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _step > 0 ? () => setState(() => _step--) : null,
                child: const Text('Back'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _step < count - 1
                    ? () => setState(() => _step++)
                    : null,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Next'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
      ],
    );
  }
}

/// Text on a card. All of it shows without scrolling; long text is drawn
/// smaller, and "Full screen" shows it large.
class _WholeCard extends StatelessWidget {
  final List<Widget> children;

  const _WholeCard({required this.children});

  @override
  Widget build(BuildContext context) => InkCard(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
    child: FitWhole(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// Handwriting as full screens, one after the other: each task's instruction,
/// the task with its timer, then a photo of the sheet.
class HandwritingPages extends StatefulWidget {
  final AssessmentController controller;
  final AssessmentContent content;

  /// Null when the module cannot be completed or skipped right now.
  final VoidCallback? onComplete;
  final VoidCallback? onSkip;

  const HandwritingPages({
    super.key,
    required this.controller,
    required this.content,
    this.onComplete,
    this.onSkip,
  });

  @override
  State<HandwritingPages> createState() => _HandwritingPagesState();
}

class _HandwritingPagesState extends State<HandwritingPages> {
  int _step = 0;

  /// Keep a running timer when turning the phone moves it on the page.
  final _timerKeys = <String, GlobalKey<_TimedRecorderState>>{};

  GlobalKey<_TimedRecorderState> _timerKey(TimedTask task) =>
      _timerKeys.putIfAbsent(task.id, GlobalKey.new);

  Widget _timer(TimedTask task) => _TimedRecorder(
    key: _timerKey(task),
    controller: widget.controller,
    activityKey: 'handwriting',
    timedItemId: task.id,
    startLabel: 'Start',
    big: true,
  );

  /// One screen: the headline, then [top] (the timer), then all of [text] on a
  /// card, without scrolling. With the phone on its side the card
  /// goes beside the rest. The mascot shows on instruction pages only, never
  /// beside the child's task.
  Widget _page(
    String title,
    String highlight, {
    Widget? top,
    bool mascot = false,
    required List<Widget> text,
  }) {
    final short = _isShort(context);
    final headline = HighlightHeadline(title, highlight: highlight);
    final card = _WholeCard(children: text);
    return Padding(
      padding: short
          ? const EdgeInsets.fromLTRB(20, 2, 20, 8)
          : const EdgeInsets.fromLTRB(20, 12, 20, 14),
      child: short
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 2,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [headline, const SizedBox(height: 4), ?top],
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(flex: 3, child: card),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                headline,
                const SizedBox(height: 8),
                if (top != null) ...[top, const SizedBox(height: 10)],
                if (mascot)
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: EdgeInsets.only(right: 18),
                      // The card below covers the mascot's lower edge.
                      child: Align(
                        widthFactor: 1,
                        heightFactor: 0.78,
                        alignment: Alignment.topCenter,
                        child: Mascot(size: 92, acts: [MascotAct.write]),
                      ),
                    ),
                  ),
                Expanded(child: card),
              ],
            ),
    );
  }

  /// The cue to photograph a task's sheet before moving on.
  Widget _photoPage(String title, String cue, TimedTask task) {
    final controller = widget.controller;
    final allowed = controller.photosAllowed;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HighlightHeadline(
            title,
            highlight: allowed ? 'Take a photo' : 'No photo',
          ),
          const SizedBox(height: 12),
          Text(
            allowed
                ? cue
                : 'The parent or guardian has not consented to photographs of '
                      'the handwriting. Please continue without a photo.',
            style: const TextStyle(
              fontSize: 18,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: AppColors.navy,
            ),
          ),
          if (allowed) ...[
            const SizedBox(height: 6),
            const Text(
              'Include the handwriting only. The child and their name should not '
              'be visible.',
              style: TextStyle(fontSize: 14, color: AppColors.navy),
            ),
            const SizedBox(height: 14),
          ] else
            const SizedBox(height: 14),
          if (allowed || controller.photoVersion(task.id) != null)
            InkCard(
              child: HandwritingPhoto(
                title: 'Handwriting photo',
                version: controller.photoVersion(task.id),
                waiting: controller.photoWaiting(task.id),
                load: () => controller.loadPhoto(task.id),
                onPick: controller.hasActiveAssessment && allowed
                    ? ({required camera}) async {
                        final path = await PhotoPicker.shared.pick(
                          camera: camera,
                        );
                        if (path != null) {
                          await controller.savePhoto(task.id, path);
                        }
                      }
                    : null,
                onDelete: () => controller.deletePhoto(task.id),
              ),
            ),
        ],
      ),
    );
  }

  /// A phone on its side.
  static bool _isShort(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 520;

  /// Instructions and questions share one font.
  Widget _main(String text, {double size = 22}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: TextStyle(
        fontSize: size,
        height: 1.5,
        fontWeight: FontWeight.w500,
        color: AppColors.navy,
      ),
    ),
  );

  Widget _badge(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Align(
      alignment: Alignment.centerLeft,
      child: InkChip(text, color: AppColors.lavender),
    ),
  );

  Widget _small(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, color: AppColors.navy),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final content = widget.content;
    final copy = content.copy;
    final dictation = content.dictation;
    final pages = [
      _page(
        'Copying:',
        'Instructions',
        mascot: true,
        text: [
          _badge('Read aloud to the child'),
          _main('"${content.handwritingIntro}"'),
          _main('"${copy.script}"'),
          _small(
            'Provide paper and a pencil. Select Start on the next page when '
            'the child begins to write.',
          ),
        ],
      ),
      _page(
        'Copying:',
        'Task',
        top: _timer(copy),
        text: [
          _Enlargeable(
            recorder: _timerKey(copy),
            full: _LargeText(copy.text),
            child: _main(copy.text),
          ),
        ],
      ),
      _photoPage(
        'Copying:',
        'Please photograph the copied text before proceeding to the next task.',
        copy,
      ),
      _page(
        'Dictation:',
        'Instructions',
        mascot: true,
        text: [
          _badge('Read aloud to the child'),
          _main('"${dictation.script}"'),
          if (dictation.note != null) _small(dictation.note!),
          _small(
            'The sentence appears on the next page and should not be visible '
            'to the child.',
          ),
        ],
      ),
      _page(
        'Dictation:',
        'Task',
        top: _timer(dictation),
        text: [
          _badge('Read aloud. Do not show to the child'),
          _Enlargeable(
            recorder: _timerKey(dictation),
            // Only the adult reads it, so it is not as large as the child's text.
            full: _LargeText(
              dictation.text,
              note: 'Do not show to the child',
              largest: 24,
            ),
            child: _main(dictation.text, size: 18),
          ),
          _small(
            'Select Stop & Save when the child has finished writing. Retain the '
            'sheet for the photograph in the next step.',
          ),
        ],
      ),
      _photoPage(
        'Dictation:',
        'Please photograph the dictated sentence to conclude this module.',
        dictation,
      ),
    ];
    final last = _step == pages.length - 1;
    // A photo page is left only with its photo, where the parent consented.
    final photoTask = switch (_step) {
      2 => copy,
      5 => dictation,
      _ => null,
    };
    final needsPhoto =
        photoTask != null && widget.controller.needsPhoto(photoTask.id);
    final forward = needsPhoto
        ? 'Photo required'
        : last
        ? 'Mark Module Completed'
        : const ['Show Question', 'Next', 'Next Task'][_step % 3];

    return Scaffold(
      // Lilac to listen, mint to write and photograph.
      backgroundColor: _step % 3 == 0
          ? AppColors.pageLilac
          : AppColors.surfaceSoft,
      appBar: AppBar(
        title: Text(
          _isShort(context)
              ? 'Handwriting • Step ${_step + 1} of ${pages.length}'
              : 'Handwriting',
        ),
        actions: [
          if (widget.onSkip != null)
            TextButton(
              onPressed: widget.onSkip,
              child: const Text('Skip Module'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: OfflineBanner(),
            ),
            // Every page stays built, so a running timer survives moving on.
            Expanded(
              child: IndexedStack(index: _step, children: pages),
            ),
            BottomDock(
              header: _isShort(context)
                  ? null
                  : Column(
                      children: [
                        PaginationDots(count: pages.length, page: _step),
                        const SizedBox(height: 4),
                        Text(
                          'Step ${_step + 1} of ${pages.length}',
                          style: const TextStyle(fontSize: 12.5, color: _muted),
                        ),
                      ],
                    ),
              child: Row(
                children: [
                  if (_step > 0) ...[
                    OutlinedButton(
                      onPressed: () => setState(() => _step--),
                      child: const Text('Back'),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: needsPhoto
                          ? null
                          : last
                          ? widget.onComplete
                          : () => setState(() => _step++),
                      iconAlignment: IconAlignment.end,
                      icon: Icon(
                        last
                            ? Icons.check_rounded
                            : Icons.arrow_forward_rounded,
                        size: 20,
                      ),
                      label: Text(forward),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadingModule extends StatefulWidget {
  final AssessmentController controller;
  final ReadingContent reading;

  const _ReadingModule({required this.controller, required this.reading});

  @override
  State<_ReadingModule> createState() => _ReadingModuleState();
}

class _ReadingModuleState extends State<_ReadingModule> {
  final _recorder = GlobalKey<_TimedRecorderState>();

  AssessmentController get controller => widget.controller;
  ReadingContent get reading => widget.reading;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Reading Passage',
      tag: reading.id,
      children: [
        _Script(reading.script),
        _AssessorText('Title (for reference)', reading.title),
        const Text(
          'Passage for the child to read:',
          style: TextStyle(fontSize: 12.5, color: _muted),
        ),
        const SizedBox(height: 4),
        _Enlargeable(
          recorder: _recorder,
          full: _LargeText(reading.passage),
          child: _ChildText(reading.passage),
        ),
        _TimedRecorder(
          key: _recorder,
          controller: controller,
          activityKey: 'reading',
          recordActivity: 'reading',
          startLabel: 'Start Recording',
        ),
        if (controller.recordingFor('reading') case final recording?)
          ReadingWords(
            recording: recording,
            allowed: controller.child.canTranscribe,
            convert: controller.transcribeReading,
            automatic: true,
          ),
      ],
    );
  }
}

class _PhonologicalModule extends StatelessWidget {
  final AssessmentController controller;
  final List<PhonologicalSection> sections;

  const _PhonologicalModule({required this.controller, required this.sections});

  @override
  Widget build(BuildContext context) {
    final items = [for (final section in sections) ...section.items];
    final marked = items
        .where((item) => controller.responseFor(item.id)?.mark != null)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$marked of ${items.length} items marked. All items must be marked '
                  'before the module can be completed. Select Not attempted if '
                  'the child does not respond.',
                  style: const TextStyle(fontSize: 14, color: _muted),
                ),
              ),
              Text(
                controller.savingAnswers ? 'Saving…' : 'All answers saved',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: controller.savingAnswers
                      ? AppColors.primaryBtn
                      : AppColors.primaryBtn,
                ),
              ),
            ],
          ),
        ),
        _Steps(
          label: 'Question',
          steps: [
            for (final section in sections)
              for (final item in section.items)
                _Panel(
                  title: section.title,
                  children: [
                    _PhonologicalItemCard(
                      key: ValueKey(item.id),
                      controller: controller,
                      item: item,
                    ),
                  ],
                ),
          ],
        ),
      ],
    );
  }
}

class _PhonologicalItemCard extends StatefulWidget {
  final AssessmentController controller;
  final PhonologicalItem item;

  const _PhonologicalItemCard({
    super.key,
    required this.controller,
    required this.item,
  });

  @override
  State<_PhonologicalItemCard> createState() => _PhonologicalItemCardState();
}

class _PhonologicalItemCardState extends State<_PhonologicalItemCard> {
  late final TextEditingController _remarks = TextEditingController(
    text: widget.controller.responseFor(widget.item.id)?.remarks ?? '',
  );

  PhonologicalItem get item => widget.item;
  AssessmentController get controller => widget.controller;

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  /// Saves a choice (multiple choice) or a mark, together with the remarks.
  /// It shows at once; the backend save happens in the background.
  Future<void> _save({String? option, ItemMark? mark}) async {
    try {
      await controller.saveAnswer(
        item.id,
        response: option,
        mark: option == null ? mark : null,
        remarks: _remarks.text,
      );
    } on ApiException catch (error) {
      if (mounted)
        _showError(context, 'Could not save Q${item.number}: $error');
    }
  }

  /// Re-saves the current answer with updated remarks.
  Future<void> _saveRemarks() async {
    final saved = controller.responseFor(item.id);
    if (saved == null) return;
    if (item.isMultipleChoice && saved.response != null) {
      await _save(option: saved.response);
    } else {
      await _save(mark: saved.mark);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = controller.responseFor(item.id);
    final enabled = controller.canRecord('phonological');
    final remarksChanged =
        saved != null && _remarks.text.trim() != (saved.remarks ?? '');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: saved?.mark == null ? AppColors.border : AppColors.primaryBtn,
          width: saved?.mark == null ? 1.5 : 2.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Q${item.number}. ${item.question}',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          if (item.stimulus case final letter?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: InkCard(
                color: AppColors.cream,
                child: Center(
                  child: Text(
                    letter,
                    style: const TextStyle(
                      fontSize: 88,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ),
          Text(
            '${item.expected == null ? 'No fixed answer: judge the child\'s response.' : 'Expected: ${item.expected}'}'
            '${item.note == null ? '' : '  (${item.note})'}',
            style: const TextStyle(fontSize: 14, color: _muted),
          ),
          const SizedBox(height: 10),
          if (item.isMultipleChoice) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (index, option) in item.options.indexed)
                  ChoiceChip(
                    label: Text(
                      '${'ABCD'[index]}: $option',
                      style: const TextStyle(fontSize: 15),
                    ),
                    selected: saved?.response == option,
                    onSelected: enabled ? (_) => _save(option: option) : null,
                  ),
                ChoiceChip(
                  label: const Text('Not attempted'),
                  selected: saved?.mark == ItemMark.notAttempted,
                  onSelected: enabled
                      ? (_) => _save(mark: ItemMark.notAttempted)
                      : null,
                ),
              ],
            ),
            if (saved?.mark != null) ...[
              const SizedBox(height: 6),
              Text(
                'Auto-marked: ${saved!.mark!.label}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryBtn,
                ),
              ),
            ],
          ] else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mark in ItemMark.values)
                  ChoiceChip(
                    label: Text(mark.label),
                    selected: saved?.mark == mark,
                    onSelected: enabled ? (_) => _save(mark: mark) : null,
                  ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _remarks,
                  enabled: enabled,
                  maxLength: 2000,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    isDense: true,
                    counterText: '',
                    hintText: 'Remarks (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: enabled && remarksChanged ? _saveRemarks : null,
                child: const Text('Save remarks'),
              ),
            ],
          ),
          if (saved == null && _remarks.text.trim().isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Remarks are saved together with the answer or mark.',
                style: TextStyle(fontSize: 12.5, color: _muted),
              ),
            ),
        ],
      ),
    );
  }
}

class _RanModule extends StatefulWidget {
  final AssessmentController controller;
  final RanContent ran;

  const _RanModule({required this.controller, required this.ran});

  @override
  State<_RanModule> createState() => _RanModuleState();
}

class _RanModuleState extends State<_RanModule> {
  final _recorder = GlobalKey<_TimedRecorderState>();

  AssessmentController get controller => widget.controller;
  RanContent get ran => widget.ran;

  /// The grid as large as fits, all items at one size.
  Widget _largeGrid(bool hasWords) => Padding(
    padding: const EdgeInsets.all(12),
    child: Center(
      child: FittedBox(
        child: Column(
          children: [
            for (final row in ran.rows)
              Row(
                children: [
                  for (final cell in row)
                    SizedBox(
                      width: hasWords ? 100 : 62,
                      height: 74,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          cell.display,
                          semanticsLabel: cell.label,
                          style: TextStyle(
                            fontSize: hasWords ? 24 : 40,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // All items keep one size, so none stands out to the child.
    final hasWords = ran.rows.any(
      (row) => row.any((cell) => cell.symbol == null && cell.label.length > 1),
    );
    return _Panel(
      title: 'Rapid Automatized Naming',
      tag: ran.id,
      children: [
        _Script(
          ran.script,
          note: 'Say "${ran.goScript}" and select Start immediately.',
        ),
        _Enlargeable(
          recorder: _recorder,
          full: _largeGrid(hasWords),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border, width: 1.5),
            ),
            child: Column(
              children: [
                for (final row in ran.rows)
                  Row(
                    children: [
                      for (final cell in row)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            // Shrinks instead of breaking a word in two.
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                cell.display,
                                textAlign: TextAlign.center,
                                semanticsLabel: cell.label,
                                style: TextStyle(
                                  fontSize: hasWords ? 24 : 40,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        _TimedRecorder(
          key: _recorder,
          controller: controller,
          activityKey: 'ran',
          timedItemId: ran.id,
          recordActivity: 'ran',
          startLabel: 'Start (Timer + Recording)',
        ),
      ],
    );
  }
}

class _MemoryModule extends StatelessWidget {
  final AssessmentController controller;
  final AssessmentContent content;

  const _MemoryModule({required this.controller, required this.content});

  @override
  Widget build(BuildContext context) {
    final memory = content.memory;
    final ids = [
      for (final (l, level) in memory.levels.indexed)
        for (var t = 0; t < level.trials.length; t++)
          content.memoryItemId(l, t),
    ];
    final entered = ids.where((id) {
      final saved = controller.responseFor(id);
      return saved?.response != null || saved?.mark != null;
    }).length;
    return _Panel(
      title: 'Digit Recall – ${memory.condition}',
      tag: 'Do not show to the child',
      children: [
        _Script(memory.script),
        const Text(
          'Read each sequence aloud, then type the numbers exactly as the child '
          'said them, including any mistakes. Present every trial, regardless '
          'of errors.',
          style: TextStyle(fontSize: 14, color: _muted),
        ),
        const SizedBox(height: 8),
        Text(
          '$entered of ${ids.length} sequences entered. '
          '${controller.savingAnswers ? 'Saving…' : 'All entries saved'}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.primaryBtn,
          ),
        ),
        const SizedBox(height: 10),
        _Steps(
          label: 'Level',
          steps: [
            for (final (l, level) in memory.levels.indexed)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    level.label,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  for (final (t, trial) in level.trials.indexed)
                    _MemoryTrial(
                      key: ValueKey(content.memoryItemId(l, t)),
                      controller: controller,
                      itemId: content.memoryItemId(l, t),
                      title: 'Trial ${t + 1}:  ${trial.join(' - ')}',
                      answer: memory.backward
                          ? trial.reversed.join(' - ')
                          : null,
                    ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// One number sequence and what the child said, typed by the adult.
class _MemoryTrial extends StatefulWidget {
  final AssessmentController controller;
  final String itemId;
  final String title;

  /// The correct answer, where it differs from what is read aloud.
  final String? answer;

  const _MemoryTrial({
    super.key,
    required this.controller,
    required this.itemId,
    required this.title,
    this.answer,
  });

  @override
  State<_MemoryTrial> createState() => _MemoryTrialState();
}

class _MemoryTrialState extends State<_MemoryTrial> {
  late final _digits = TextEditingController(
    text: widget.controller.responseFor(widget.itemId)?.response ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _digits.dispose();
    super.dispose();
  }

  /// Saves what was typed, or with [noAnswer] that the child said nothing.
  /// Neither one clears the entry.
  Future<void> _save({bool noAnswer = false}) async {
    final typed = _digits.text;
    final controller = widget.controller;
    if (typed.isEmpty &&
        !noAnswer &&
        controller.statusOf('memory') == ActivityStatus.completed) {
      setState(() => _error = 'Type the numbers or select No answer');
      return;
    }
    setState(() => _error = null);
    try {
      await controller.saveAnswer(
        widget.itemId,
        activityKey: 'memory',
        response: typed.isEmpty ? null : typed,
        mark: noAnswer ? ItemMark.notAttempted : null,
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = 'Not saved: ${error.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.controller.canRecord('memory');
    final noAnswer =
        widget.controller.responseFor(widget.itemId)?.mark ==
        ItemMark.notAttempted;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: const TextStyle(fontSize: 22, color: AppColors.textHeading),
          ),
          if (widget.answer case final answer?)
            Text(
              'Correct answer: $answer',
              style: const TextStyle(fontSize: 14, color: _muted),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _digits,
            enabled: enabled,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(20),
            ],
            onChanged: (_) => _save(),
            style: const TextStyle(fontSize: 22, letterSpacing: 6),
            decoration: InputDecoration(
              labelText: 'What the child said',
              errorText: _error,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 4),
          FilterChip(
            label: const Text('No answer'),
            selected: noAnswer,
            onSelected: enabled
                ? (selected) {
                    _digits.clear();
                    _save(noAnswer: selected);
                  }
                : null,
          ),
        ],
      ),
    );
  }
}
