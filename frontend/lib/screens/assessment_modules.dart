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

// --- Shared building blocks ------------------------------------------------------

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

  const _TimedRecorder({
    super.key,
    required this.controller,
    required this.activityKey,
    this.timedItemId,
    this.recordActivity,
    required this.startLabel,
  });

  @override
  State<_TimedRecorder> createState() => _TimedRecorderState();
}

class _TimedRecorderState extends State<_TimedRecorder> {
  final AudioRecorder _recorder = AudioRecorder.create();
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  bool _saving = false;
  bool _starting = false;

  /// An attempt that could not be saved, kept for a retry. The file is null
  /// for a task that is only timed.
  String? _pendingFile;
  int? _pendingDurationMs;

  /// An attempt was kept since this page opened, perhaps only on the phone.
  bool _kept = false;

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

  /// An attempt is saved on the server or on the phone.
  bool get _hasSaved =>
      (widget.timedItemId != null &&
          controller.responseFor(widget.timedItemId!)?.durationMs != null) ||
      (widget.recordActivity != null &&
          controller.recordingFor(widget.recordActivity!) != null);

  /// There is an attempt, saved or not, so the task can be tried again.
  bool get _hasAttempt => _hasSaved || _kept || _pendingDurationMs != null;

  Future<void> _start() async {
    // A second tap while the microphone opens does nothing.
    if (_starting || _saving || _stopwatch.isRunning) return;
    _starting = true;
    try {
      await _begin();
    } finally {
      _starting = false;
    }
  }

  Future<void> _begin() async {
    if (_hasAttempt) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Try this task again?'),
          content: Text(
            widget.recordActivity == null
                ? 'The new time will replace the last one.'
                : 'The new recording will replace the last one.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep the last one'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Yes, try again'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }

    if (widget.recordActivity != null) {
      try {
        await _recorder.start(widget.recordActivity!);
      } on AudioRecorderException catch (error) {
        if (mounted) _showError(context, error.message);
        return;
      }
    }
    if (!mounted) return;
    _pendingFile = null;
    _pendingDurationMs = null;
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
    if (!_stopwatch.isRunning) return;
    _stopwatch.stop();
    _ticker?.cancel();
    setState(() => _saving = true);
    final durationMs = _stopwatch.elapsedMilliseconds;
    String? file;
    if (widget.recordActivity != null) {
      try {
        file = await _recorder.stop();
      } on AudioRecorderException catch (error) {
        // Without its recording the attempt is of no use: try again.
        if (mounted) {
          setState(() => _saving = false);
          _showError(context, error.message);
        }
        return;
      }
    }
    if (!mounted) return;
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
      _pendingDurationMs = null;
      _kept = true;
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
    final again = !running && !_saving && _hasAttempt;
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
        running
            ? Icons.stop_rounded
            : again
            ? Icons.replay_rounded
            : widget.recordActivity != null
            ? Icons.mic_rounded
            : Icons.play_arrow_rounded,
        size: 26,
      ),
      label: Text(
        _saving
            ? 'Saving…'
            : running
            ? 'Stop & Save'
            : again
            ? 'Try Again'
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
                flex: 2,
                child: FittedBox(fit: BoxFit.scaleDown, child: time),
              ),
              const SizedBox(width: 12),
              Expanded(flex: 3, child: button),
            ],
          )
        else ...[
          time,
          const SizedBox(height: 4),
          button,
        ],
        if (running && widget.recordActivity != null) ...[
          const SizedBox(height: 8),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.fiber_manual_record_rounded,
                size: 16,
                color: AppColors.danger,
              ),
              SizedBox(width: 6),
              Text('Recording…', style: TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
        ],
        if (_pendingDurationMs != null && !running && !_saving) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _save(_pendingDurationMs!, _pendingFile),
            icon: const Icon(Icons.cloud_upload_outlined, size: 18),
            label: Text(
              widget.recordActivity == null
                  ? 'Not saved. Save the time'
                  : 'Not saved. Save the recording',
            ),
          ),
        ],
        if (again &&
            _kept &&
            _pendingDurationMs == null &&
            widget.recordActivity != null &&
            savedRecording == null) ...[
          const SizedBox(height: 8),
          const Text(
            'Recording kept on this device. It is uploaded when the internet '
            'is back.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.navy,
            ),
          ),
        ],
        if (!running && (savedDuration != null || savedRecording != null)) ...[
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
    final again = !running && !saving && recorder._hasAttempt;
    final failed = again && recorder._pendingDurationMs != null;
    final row = Row(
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
              ? recorder._stop
              : canStart
              ? recorder._start
              : null,
          icon: Icon(
            running
                ? Icons.stop_rounded
                : again
                ? Icons.replay_rounded
                : Icons.play_arrow_rounded,
            size: 24,
          ),
          label: Text(
            saving
                ? 'Saving…'
                : running
                ? 'Stop'
                : again
                ? 'Try Again'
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
    if (!again) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        const SizedBox(height: 4),
        Text(
          failed
              ? 'Not saved. Minimize to save it, or try again.'
              : 'Saved. Minimize to go on, or try again.',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.navy,
          ),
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
    this.fill = false,
    required this.child,
  });

  final GlobalKey<_TimedRecorderState> recorder;
  final Widget full;

  /// The child takes all the height there is.
  final bool fill;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    void open() => recorder.currentState?.openFullScreen(full);
    return GestureDetector(
      onTap: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: open,
              icon: const Icon(Icons.open_in_full_rounded, size: 18),
              label: const Text('Full screen'),
            ),
          ),
          fill ? Expanded(child: child) : child,
        ],
      ),
    );
  }
}

// --- Modules ---------------------------------------------------------------------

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

/// One page of a module.
class _ModulePage {
  const _ModulePage(
    this.child, {
    this.listen = false,
    this.forward = 'Next',
    this.label,
    this.photoOf,
  });

  final Widget child;

  /// Instructions, on lilac; tasks are on mint.
  final bool listen;

  /// The main button; on the last page it completes the module.
  final String forward;

  /// Shown instead of "Step 2 of 6", such as "Question 1 of 8".
  final String? label;

  /// The task whose photo is taken here.
  final String? photoOf;
}

/// A module as full screens, one after the other: the instructions, then the
/// tasks, with Back and the way on at the bottom. All modules look the same.
class ModulePages extends StatefulWidget {
  final AssessmentController controller;
  final AssessmentActivity activity;
  final AssessmentContent content;

  /// Null when the module cannot be completed or skipped right now.
  final VoidCallback? onComplete;
  final VoidCallback? onSkip;

  const ModulePages({
    super.key,
    required this.controller,
    required this.activity,
    required this.content,
    this.onComplete,
    this.onSkip,
  });

  @override
  State<ModulePages> createState() => _ModulePagesState();
}

class _ModulePagesState extends State<ModulePages> {
  int _step = 0;

  /// Keep a running timer when turning the phone moves it on the page.
  final _timerKeys = <String, GlobalKey<_TimedRecorderState>>{};

  AssessmentController get controller => widget.controller;
  AssessmentContent get content => widget.content;
  String get _short => widget.activity.shortTitle;

  GlobalKey<_TimedRecorderState> _timerKey(String id) =>
      _timerKeys.putIfAbsent(id, GlobalKey.new);

  Widget _timer(TimedTask task) => _TimedRecorder(
    key: _timerKey(task.id),
    controller: controller,
    activityKey: 'handwriting',
    timedItemId: task.id,
    startLabel: 'Start',
  );

  /// One screen: the headline, then [top] (the timer), then all of [text] on a
  /// card, without scrolling. With the phone on its side the card goes beside
  /// the rest. The mascot shows on instruction pages only, never beside the
  /// child's task.
  Widget _page(
    String title,
    String highlight, {
    Widget? top,
    bool mascot = false,
    required List<Widget> text,
  }) => _frame(
    title,
    highlight,
    top: top,
    mascot: mascot,
    card: _WholeCard(children: text),
  );

  Widget _frame(
    String title,
    String highlight, {
    Widget? top,
    bool mascot = false,
    required Widget card,
  }) {
    final short = _isShort(context);
    final headline = HighlightHeadline(title, highlight: highlight);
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
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 18),
                      child: Mascot(
                        size: 92,
                        acts: [MascotAct.ofModule(widget.activity.id)],
                      ),
                    ),
                  ),
                Expanded(child: card),
              ],
            ),
    );
  }

  /// A page with something to type or choose. It scrolls only when the
  /// keyboard or very large text leaves too little room.
  Widget _entryPage(String title, String highlight, List<Widget> children) {
    final short = _isShort(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, short ? 2 : 12, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HighlightHeadline(title, highlight: highlight),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  /// The cue to photograph a task's sheet before moving on.
  Widget _photoPage(String title, String cue, TimedTask task) {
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

  /// The instructions of a module, one page for each.
  List<_ModulePage> _guide(
    List<(String, List<Widget>)> steps, {
    required String then,
  }) => [
    for (final (i, (title, text)) in steps.indexed)
      _ModulePage(
        _page('$_short:', title, mascot: true, text: text),
        listen: true,
        forward: i == steps.length - 1 ? then : 'Next',
      ),
  ];

  /// What the adult reads to the child.
  (String, List<Widget>) _readAloud(String script, {String? note}) => (
    'Instructions',
    [
      _badge('Read aloud to the child'),
      _main('"$script"'),
      if (note != null) _small(note),
    ],
  );

  List<_ModulePage> get _pages => switch (widget.activity.id) {
    'handwriting' => _handwriting(),
    'reading' => _reading(),
    'phonological' => _phonological(),
    'ran' => _ran(),
    _ => _memory(),
  };

  List<_ModulePage> _handwriting() {
    final copy = content.copy;
    final dictation = content.dictation;
    return [
      _ModulePage(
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
        listen: true,
        forward: 'Show Question',
      ),
      _ModulePage(
        _page(
          'Copying:',
          'Task',
          top: _timer(copy),
          text: [
            _Enlargeable(
              recorder: _timerKey(copy.id),
              full: _LargeText(copy.text),
              child: _main(copy.text),
            ),
          ],
        ),
      ),
      _ModulePage(
        _photoPage(
          'Copying:',
          'Please photograph the copied text before proceeding to the next task.',
          copy,
        ),
        photoOf: copy.id,
        forward: 'Next Task',
      ),
      _ModulePage(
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
        listen: true,
        forward: 'Show Question',
      ),
      _ModulePage(
        _page(
          'Dictation:',
          'Task',
          top: _timer(dictation),
          text: [
            _badge('Read aloud. Do not show to the child'),
            _Enlargeable(
              recorder: _timerKey(dictation.id),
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
      ),
      _ModulePage(
        _photoPage(
          'Dictation:',
          'Please photograph the dictated sentence to conclude this module.',
          dictation,
        ),
        photoOf: dictation.id,
      ),
    ];
  }

  List<_ModulePage> _reading() {
    final reading = content.reading;
    final key = _timerKey(reading.id);
    final recording = controller.recordingFor('reading');
    return [
      ..._guide([
        (
          'Purpose',
          [
            _main(
              'This activity records how the child reads a short passage '
              'aloud.',
            ),
          ],
        ),
        (
          'Procedure',
          [
            _main(
              'Read the instruction to the child. Select Start Recording '
              'before the child begins, and Stop & Save when the passage is '
              'finished.',
            ),
          ],
        ),
        (
          'Recording',
          [
            _main(
              'An audio recording is required to complete this module. A '
              'quiet room is recommended.',
            ),
          ],
        ),
        _readAloud(
          reading.script,
          note: 'The passage for the child is on the next page.',
        ),
      ], then: 'Show Questions'),
      _ModulePage(
        _page(
          'Reading:',
          'Task',
          top: _TimedRecorder(
            key: key,
            controller: controller,
            activityKey: 'reading',
            recordActivity: 'reading',
            startLabel: 'Start Recording',
          ),
          text: [
            _Enlargeable(
              recorder: key,
              full: _LargeText(reading.passage),
              child: _main(reading.passage),
            ),
            _small('Title (for reference): ${reading.title} (${reading.id})'),
          ],
        ),
      ),
      _ModulePage(
        _entryPage('Reading:', 'Check the words', [
          if (recording == null)
            const InkCard(
              child: Text(
                'There is no recording yet. Go back and record the child '
                'reading the passage.',
                style: TextStyle(fontSize: 18, height: 1.45),
              ),
            )
          else
            InkCard(
              child: ReadingWords(
                recording: recording,
                allowed: controller.child.canTranscribe,
                convert: controller.transcribeReading,
                automatic: true,
              ),
            ),
        ]),
      ),
    ];
  }

  List<_ModulePage> _phonological() {
    final items = [
      for (final section in content.phonological)
        for (final item in section.items) (section.title, item),
    ];
    final marked = items
        .where((i) => controller.responseFor(i.$2.id)?.mark != null)
        .length;
    return [
      ..._guide([
        (
          'Purpose',
          [
            _main(
              'This activity records how the child identifies and works with '
              'the sounds in spoken words.',
            ),
          ],
        ),
        (
          'Procedure',
          [
            _main(
              'Read each question aloud and allow the child to respond. '
              'Present the questions one at a time, in the order shown.',
            ),
          ],
        ),
        (
          'Scoring',
          [
            _main(
              'If answer options are shown, select the option the child '
              'gives. Otherwise, mark the response Correct or Incorrect. If '
              'the child does not respond, select Not attempted. Every item '
              'must be marked; remarks are optional.',
            ),
          ],
        ),
      ], then: 'Show Questions'),
      for (final (i, (section, item)) in items.indexed)
        _ModulePage(
          _entryPage('Question ${i + 1}:', section, [
            _PhonologicalItemCard(
              key: ValueKey(item.id),
              controller: controller,
              item: item,
            ),
            const SizedBox(height: 12),
            _saved(
              '$marked of ${items.length} items marked. All items must be '
                  'marked before the module can be completed.',
              'All answers saved',
            ),
          ]),
          label: 'Question ${i + 1} of ${items.length}',
        ),
    ];
  }

  List<_ModulePage> _ran() {
    final ran = content.ran;
    final key = _timerKey(ran.id);
    return [
      ..._guide([
        (
          'Purpose',
          [
            _main(
              'This activity records how quickly and accurately the child '
              'names a series of familiar items.',
            ),
          ],
        ),
        (
          'Procedure',
          [
            _main(
              'Read the instruction to the child. Say "${ran.goScript}" and '
              'select Start. The child names the items from left to right. '
              'Select Stop & Save after the last item.',
            ),
          ],
        ),
        (
          'Recording',
          [
            _main(
              'The time and an audio recording are saved together. Both are '
              'required to complete this module.',
            ),
          ],
        ),
        _readAloud(
          ran.script,
          note:
              'On the next page, say "${ran.goScript}" and select Start '
              'immediately.',
        ),
      ], then: 'Show Questions'),
      _ModulePage(
        _frame(
          '$_short:',
          'Task',
          top: _TimedRecorder(
            key: key,
            controller: controller,
            activityKey: 'ran',
            timedItemId: ran.id,
            recordActivity: 'ran',
            startLabel: 'Start Recording',
          ),
          card: InkCard(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: _Enlargeable(
              recorder: key,
              full: _RanGrid(ran),
              fill: true,
              child: _RanGrid(ran),
            ),
          ),
        ),
      ),
    ];
  }

  List<_ModulePage> _memory() {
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
    return [
      ..._guide([
        (
          'Purpose',
          [
            _main(
              'This activity records how accurately the child repeats '
              'sequences of numbers from memory.',
            ),
          ],
        ),
        (
          'Procedure',
          [
            _main(
              'Read each sequence aloud, one number per second, and allow the '
              'child to repeat it. Present every trial, regardless of errors. '
              'The numbers should not be visible to the child.',
            ),
          ],
        ),
        (
          'Recording',
          [
            _main(
              'Type the numbers exactly as the child said them, including any '
              'mistakes. Select No answer if the child does not respond. No '
              'audio is recorded.',
            ),
          ],
        ),
        _readAloud(memory.script),
      ], then: 'Show Questions'),
      for (final (l, level) in memory.levels.indexed)
        _ModulePage(
          _entryPage('$_short:', level.label, [
            _badge('Read aloud. Do not show to the child'),
            InkCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _small('Digit Recall – ${memory.condition}'),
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
            ),
            const SizedBox(height: 12),
            _saved(
              '$entered of ${ids.length} sequences entered.',
              'All entries saved',
            ),
          ]),
          label: 'Level ${l + 1} of ${memory.levels.length}',
        ),
    ];
  }

  /// How much is answered, and whether it has reached the server.
  Widget _saved(String count, String done) => Text(
    '$count ${controller.savingAnswers ? 'Saving…' : done}',
    style: const TextStyle(
      fontSize: 14,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: AppColors.primaryBtn,
    ),
  );

  void _go(int step) {
    // Closes the keyboard of the page that is left.
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    final page = pages[_step];
    final last = _step == pages.length - 1;
    // A photo page is left only with its photo, where the parent consented.
    final needsPhoto =
        page.photoOf != null && controller.needsPhoto(page.photoOf!);
    final label = page.label ?? 'Step ${_step + 1} of ${pages.length}';
    // While typing, the room is needed for the page.
    final tight =
        _isShort(context) || MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      // Lilac to listen, mint to do the task.
      backgroundColor: page.listen
          ? AppColors.pageLilac
          : AppColors.surfaceSoft,
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: Text(tight ? '$_short • $label' : _short),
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
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: IndexedStack(
                    index: _step,
                    sizing: StackFit.expand,
                    children: [
                      for (final (i, p) in pages.indexed)
                        TickerMode(enabled: i == _step, child: p.child),
                    ],
                  ),
                ),
              ),
            ),
            BottomDock(
              header: tight
                  ? null
                  : Column(
                      children: [
                        PaginationDots(count: pages.length, page: _step),
                        const SizedBox(height: 4),
                        Text(
                          label,
                          style: const TextStyle(fontSize: 12.5, color: _muted),
                        ),
                      ],
                    ),
              child: Row(
                children: [
                  if (_step > 0) ...[
                    OutlinedButton(
                      onPressed: () => _go(_step - 1),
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
                          : () => _go(_step + 1),
                      iconAlignment: IconAlignment.end,
                      icon: Icon(
                        last
                            ? Icons.check_rounded
                            : Icons.arrow_forward_rounded,
                        size: 20,
                      ),
                      label: Text(
                        needsPhoto
                            ? 'Photo required'
                            : last
                            ? 'Mark Module Completed'
                            : page.forward,
                      ),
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

/// The items to name, as large as fits and all at one size, so none stands
/// out to the child.
class _RanGrid extends StatelessWidget {
  const _RanGrid(this.ran);

  final RanContent ran;

  @override
  Widget build(BuildContext context) {
    final hasWords = ran.rows.any(
      (row) => row.any((cell) => cell.symbol == null && cell.label.length > 1),
    );
    return Center(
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

    return InkCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Q${item.number}. ${item.question}',
            style: const TextStyle(
              fontSize: 22,
              height: 1.4,
              fontWeight: FontWeight.w600,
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
