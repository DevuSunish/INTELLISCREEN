import 'package:flutter/material.dart';

import '../models/child_record.dart';
import '../services/api_client.dart';
import '../services/child_api_service.dart';
import 'children_screen.dart' show LoadErrorCard;

/// Read-only view of what was saved for one assessment: marks, chosen options,
/// remarks, timings and recordings. No totals or scores are computed.
class AssessmentRecordScreen extends StatefulWidget {
  final AssessmentSummary assessment;
  final ChildApiService? api;

  const AssessmentRecordScreen({super.key, required this.assessment, this.api});

  @override
  State<AssessmentRecordScreen> createState() => _AssessmentRecordScreenState();
}

class _AssessmentRecordScreenState extends State<AssessmentRecordScreen> {
  late final ChildApiService _api = widget.api ?? ChildApiService();

  AssessmentContent? _content;
  Map<String, SavedResponse> _responses = const {};
  Map<String, SavedRecording> _recordings = const {};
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
      ]);
      _content = results[0] as AssessmentContent;
      _responses = {
        for (final r in results[1] as List<SavedResponse>) r.itemId: r,
      };
      _recordings = {
        for (final r in results[2] as List<SavedRecording>) r.activityKey: r,
      };
    } on ApiException catch (error) {
      _error = error.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  String _durationOf(String itemId) {
    final ms = _responses[itemId]?.durationMs;
    return ms == null ? 'not recorded' : formatDuration(ms);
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
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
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
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                Text(
                  status.label,
                  style: TextStyle(
                    fontSize: 11,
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

  Widget _line(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        height: 1.4,
        color: Color(0xFF334155),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final content = _content;
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Assessment #${widget.assessment.id}',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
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
                        'Session 1 • ${ageGroupLabel(content!.ageGroup)} • ${widget.assessment.status.label}',
                      ),
                      const SizedBox(height: 8),
                      _section('handwriting', 'Handwriting', [
                        _line(
                          'Copying (${content.copy.id}): ${_durationOf(content.copy.id)}',
                        ),
                        _line(
                          'Dictation (${content.dictation.id}): ${_durationOf(content.dictation.id)}',
                        ),
                      ]),
                      _section('reading', 'Reading', [
                        _line('Audio: ${_recordingOf('reading')}'),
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
                        [_line('Audio: ${_recordingOf('memory')}')],
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
