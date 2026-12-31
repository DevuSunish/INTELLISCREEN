import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../models/child_record.dart';
import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../widgets/handwriting_photo.dart';
import '../widgets/reading_words.dart';
import 'children_screen.dart' show LoadErrorCard;
import 'report_screen.dart';

/// Read-only view of what was saved for one assessment: marks, chosen options,
/// remarks, timings and recordings. No totals or scores are computed.
class AssessmentRecordScreen extends StatefulWidget {
  final AssessmentSummary assessment;
  final ChildApiService? api;

  /// Set when the report of this screening may be opened.
  final ChildRecord? child;

  const AssessmentRecordScreen({
    super.key,
    required this.assessment,
    this.api,
    this.child,
  });

  @override
  State<AssessmentRecordScreen> createState() => _AssessmentRecordScreenState();
}

class _AssessmentRecordScreenState extends State<AssessmentRecordScreen> {
  late final ChildApiService _api = widget.api ?? ChildApiService();

  AssessmentContent? _content;
  Map<String, SavedResponse> _responses = const {};
  Map<String, SavedRecording> _recordings = const {};
  Map<String, SavedPhoto> _photos = const {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final id = widget.assessment.id;
    try {
      final results = await Future.wait([
        _api.getContent(id),
        _api.getResponses(id),
        _api.getRecordings(id),
        _api.getPhotos(id),
      ]);
      _content = results[0] as AssessmentContent;
      _responses = {
        for (final r in results[1] as List<SavedResponse>) r.itemId: r,
      };
      _recordings = {
        for (final r in results[2] as List<SavedRecording>) r.activityKey: r,
      };
      _photos = {for (final p in results[3] as List<SavedPhoto>) p.itemId: p};
    } on ApiException catch (error) {
      _error = error.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  String _durationOf(String itemId) {
    final ms = _responses[itemId]?.durationMs;
    return ms == null ? 'not recorded' : formatDuration(ms);
  }

  /// The saved handwriting photo of a task; it can still be deleted here.
  Widget _photoOf(String title, String itemId) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: HandwritingPhoto(
      title: title,
      version: _photos[itemId]?.updatedAt,
      load: () => _api.getPhoto(widget.assessment.id, itemId),
      onDelete: () async {
        await _api.deletePhoto(widget.assessment.id, itemId);
        if (mounted) {
          setState(() => _photos = Map.of(_photos)..remove(itemId));
        }
      },
    ),
  );

  Future<void> _transcribe() async {
    final saved = await _api.transcribeReading(widget.assessment.id);
    if (mounted) {
      setState(() => _recordings = {..._recordings, 'reading': saved});
    }
  }

  /// What the child said in a digit-recall trial, as typed.
  String _typedDigits(String itemId) {
    final saved = _responses[itemId];
    final said = saved?.response;
    if (said == null) {
      return saved?.mark == ItemMark.notAttempted ? 'No answer' : 'not entered';
    }
    return '${said.split('').join(' ')}  ${saved?.mark?.label ?? ''}';
  }

  String _recordingOf(String activityKey) {
    final recording = _recordings[activityKey];
    if (recording == null) return 'not recorded';
    final length = recording.durationMs == null
        ? ''
        : '${formatDuration(recording.durationMs!)}, ';
    return 'saved ($length${(recording.sizeBytes / 1024).toStringAsFixed(0)} KB)';
  }

  Widget _section(String key, String title, List<Widget> lines) {
    final status = widget.assessment.statusOf(key);
    return InkCard(
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surfaceWhite,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textHeading,
                    ),
                  ),
                ),
                Text(
                  status.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: status.textColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...lines,
          ],
        ),
      ),
    );
  }

  /// Counts of the saved marks and the screening result, if a model gave one.
  Widget _results() {
    final result = widget.assessment.result;
    return InkCard(
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surfaceSky,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Results',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textHeading,
              ),
            ),
            const SizedBox(height: 8),
            _line(
              'Activities completed: ${widget.assessment.completedActivityCount}'
              ' of ${ScreeningActivities.all.length}',
            ),
            for (final summary in markSummaries(_responses.values))
              _line(summary),
            _line(
              result == null
                  ? switch (widget.assessment.inferenceStatus) {
                      InferenceStatus.pending =>
                        'Screening result: the model is running',
                      InferenceStatus.failed =>
                        'Screening result: the model run failed; it can be '
                            'retried',
                      _ =>
                        'Screening result: not available (no screening model '
                            'yet)',
                    }
                  : 'Screening result: '
                        '${result.resultCategory ?? 'not provided'}',
            ),
            if (result?.confidenceScore case final confidence?)
              _line('Confidence: ${(confidence * 100).toStringAsFixed(0)}%'),
            if (result?.modelVersion case final version?)
              _line('Model: $version'),
            for (final MapEntry(:key, :value)
                in (result?.modalityScores ?? const {}).entries)
              _line('$key: ${(value * 100).toStringAsFixed(0)}%'),
          ],
        ),
      ),
    );
  }

  Widget _line(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        height: 1.4,
        color: AppColors.textHeading,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final content = _content;
    return Scaffold(
      backgroundColor: AppColors.surfaceSoft,
      appBar: AppBar(
        title: Text(
          'Assessment #${widget.assessment.id}',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textHeading,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: LoadErrorCard(
                      title: 'Could not load the saved assessment',
                      message: _error!,
                      onRetry: _load,
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      _line(
                        '${sessionLabel(content!.session)} • ${ageGroupLabel(content.ageGroup)} • ${widget.assessment.status.label}',
                      ),
                      const SizedBox(height: 8),
                      if (widget.child case final child?) ...[
                        ElevatedButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReportScreen(
                                child: child,
                                assessment: widget.assessment,
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.description_outlined,
                            size: 20,
                          ),
                          label: const Text('View this report'),
                        ),
                        const SizedBox(height: 14),
                      ],
                      _results(),
                      _section('handwriting', 'Handwriting', [
                        _line(
                          'Copying (${content.copy.id}): ${_durationOf(content.copy.id)}',
                        ),
                        _line(
                          'Dictation (${content.dictation.id}): ${_durationOf(content.dictation.id)}',
                        ),
                        _photoOf('Copying photo', content.copy.id),
                        _photoOf('Dictation photo', content.dictation.id),
                      ]),
                      _section('reading', 'Reading', [
                        _line('Audio: ${_recordingOf('reading')}'),
                        if (_recordings['reading'] case final recording?) ...[
                          _line('Passage: ${content.reading.passage}'),
                          ReadingWords(
                            recording: recording,
                            // The server checks the parent's consent.
                            allowed: true,
                            convert: _transcribe,
                          ),
                        ],
                      ]),
                      _section('phonological', 'Phonological Awareness', [
                        for (final item in content.phonologicalItems)
                          _line(
                            'Q${item.number}. ${item.question}  →  '
                            '${_responses[item.id]?.response == null ? '' : '"${_responses[item.id]!.response}" '}'
                            '${_responses[item.id]?.mark?.label ?? 'not marked'}'
                            '${_responses[item.id]?.remarks == null ? '' : '  • Remarks: ${_responses[item.id]!.remarks}'}',
                          ),
                      ]),
                      _section('ran', 'Rapid Automatized Naming', [
                        _line(
                          'Time (${content.ran.id}): ${_durationOf(content.ran.id)}',
                        ),
                        _line('Audio: ${_recordingOf('ran')}'),
                      ]),
                      _section(
                        'memory',
                        'Memory (Digit Recall – ${content.memory.condition})',
                        [
                          for (final (l, level)
                              in content.memory.levels.indexed)
                            for (final (t, trial) in level.trials.indexed)
                              _line(
                                '${trial.join(' ')}  →  '
                                '${_typedDigits(content.memoryItemId(l, t))}',
                              ),
                          // Assessments from before the numbers were typed.
                          if (_recordings.containsKey('memory'))
                            _line('Audio: ${_recordingOf('memory')}'),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
