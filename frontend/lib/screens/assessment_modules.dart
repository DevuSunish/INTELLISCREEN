import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../models/child_record.dart';
import '../services/api_client.dart';
import '../services/audio_recorder.dart';
import '../state/assessment_controller.dart';

const _ink = AppColors.textHeading;
const _muted = AppColors.textMuted;
const _border = AppColors.border;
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
      case 'handwriting':
        return _HandwritingModule(controller: controller, content: content);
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
        return _MemoryModule(controller: controller, memory: content.memory);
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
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
        border: Border.all(color: AppColors.surfaceSky),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Assessor says:',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryBtn,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '"$text"',
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              fontStyle: FontStyle.italic,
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
        color: AppColors.surfaceSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.peach),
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

  const _TimedRecorder({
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
  final AudioRecorder _recorder = AudioRecorder();
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  bool _saving = false;

  /// A recording whose upload failed, kept for a retry.
  String? _pendingFile;
  int? _pendingDurationMs;

  AssessmentController get controller => widget.controller;

  @override
  void dispose() {
    _ticker?.cancel();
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

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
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
              Row(
                mainAxisSize: MainAxisSize.min,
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

// --- Modules ---------------------------------------------------------------------

class _HandwritingModule extends StatelessWidget {
  final AssessmentController controller;
  final AssessmentContent content;

  const _HandwritingModule({required this.controller, required this.content});

  @override
  Widget build(BuildContext context) {
    final copy = content.copy;
    final dictation = content.dictation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Script(content.handwritingIntro),
        _Panel(
          title: 'Copying',
          tag: copy.id,
          children: [
            _Script(copy.script),
            const Text(
              'Shown to the child:',
              style: TextStyle(fontSize: 12.5, color: _muted),
            ),
            const SizedBox(height: 4),
            _ChildText(copy.text),
            _TimedRecorder(
              controller: controller,
              activityKey: 'handwriting',
              timedItemId: copy.id,
              startLabel: 'Start Timer',
            ),
          ],
        ),
        _Panel(
          title: 'Dictation',
          tag: dictation.id,
          children: [
            _Script(dictation.script, note: dictation.note),
            _AssessorText('Assessor only – read aloud', dictation.text),
            _TimedRecorder(
              controller: controller,
              activityKey: 'handwriting',
              timedItemId: dictation.id,
              startLabel: 'Start Timer',
            ),
          ],
        ),
        const Text(
          'The paper sheet is kept and photographed separately.',
          style: TextStyle(fontSize: 12.5, color: _muted),
        ),
      ],
    );
  }
}

class _ReadingModule extends StatelessWidget {
  final AssessmentController controller;
  final ReadingContent reading;

  const _ReadingModule({required this.controller, required this.reading});

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Reading Passage',
      tag: reading.id,
      children: [
        _Script(reading.script),
        _AssessorText('Title (assessor view only)', reading.title),
        const Text(
          'Shown to the child:',
          style: TextStyle(fontSize: 12.5, color: _muted),
        ),
        const SizedBox(height: 4),
        _ChildText(reading.passage),
        _TimedRecorder(
          controller: controller,
          activityKey: 'reading',
          recordActivity: 'reading',
          startLabel: 'Start Recording',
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
                  '$marked of ${items.length} items marked. Every item must be marked '
                  '(Not attempted is allowed) before the module can be completed.',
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
        for (final section in sections)
          _Panel(
            title: section.title,
            children: [
              for (final item in section.items)
                _PhonologicalItemCard(
                  key: ValueKey(item.id),
                  controller: controller,
                  item: item,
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
          color: saved?.mark == null ? _border : AppColors.surfaceSky,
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
          Text(
            'Expected: ${item.expected}${item.note == null ? '' : '  (${item.note})'}',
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

class _RanModule extends StatelessWidget {
  final AssessmentController controller;
  final RanContent ran;

  const _RanModule({required this.controller, required this.ran});

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Rapid Automatized Naming',
      tag: ran.id,
      children: [
        _Script(
          ran.script,
          note: 'Then say: "${ran.goScript}" and press Start.',
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.peach),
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
                          child: Text(
                            cell.display,
                            textAlign: TextAlign.center,
                            semanticsLabel: cell.label,
                            style: const TextStyle(
                              fontSize: 40,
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
        _TimedRecorder(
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
  final MemoryContent memory;

  const _MemoryModule({required this.controller, required this.memory});

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Digit Recall – ${memory.condition}',
      tag: 'Assessor only',
      children: [
        _Script(memory.script),
        const Text(
          'Start the recording, read each sequence aloud in order, then stop after the last trial. '
          'All trials are given (no stop rule).',
          style: TextStyle(fontSize: 14, color: _muted),
        ),
        const SizedBox(height: 10),
        for (final level in memory.levels)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  level.label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 4),
                for (final (index, trial) in level.trials.indexed)
                  Text(
                    'Trial ${index + 1}:  ${trial.join(' - ')}',
                    style: const TextStyle(
                      fontSize: 18,
                      height: 1.5,
                      color: AppColors.textHeading,
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        _TimedRecorder(
          controller: controller,
          activityKey: 'memory',
          recordActivity: 'memory',
          startLabel: 'Start Recording',
        ),
      ],
    );
  }
}
