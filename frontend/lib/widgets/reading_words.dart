import 'package:flutter/material.dart';

import '../models/child_record.dart';
import '../services/api_client.dart';
import '../theme/app_colors.dart';

/// The words heard in the reading recording, to be checked by a person.
/// Words the service was unsure of are marked.
class ReadingWords extends StatefulWidget {
  const ReadingWords({
    super.key,
    required this.recording,
    required this.allowed,
    required this.convert,
    this.automatic = false,
  });

  final SavedRecording recording;

  /// The parent consented to speech to text.
  final bool allowed;

  /// Asks the server for the words; the parent widget then passes the updated
  /// recording.
  final Future<void> Function() convert;

  /// Convert as soon as there is a recording, without a tap.
  final bool automatic;

  @override
  State<ReadingWords> createState() => _ReadingWordsState();
}

class _ReadingWordsState extends State<ReadingWords> {
  bool _working = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _convertIfAutomatic();
  }

  @override
  void didUpdateWidget(ReadingWords old) {
    super.didUpdateWidget(old);
    if (old.recording.updatedAt != widget.recording.updatedAt) {
      _error = null;
      _convertIfAutomatic();
    }
  }

  void _convertIfAutomatic() {
    if (widget.automatic &&
        widget.allowed &&
        widget.recording.transcript == null) {
      // After this frame: the conversion notifies widgets being built now.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _convert();
      });
    }
  }

  Future<void> _convert() async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    final version = widget.recording.updatedAt;
    String? error;
    try {
      await widget.convert();
    } on ApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    final replaced = version != widget.recording.updatedAt;
    setState(() {
      _working = false;
      _error = replaced ? null : error;
    });
    // Recorded again while the old words were on their way.
    if (replaced) _convertIfAutomatic();
  }

  Widget _word(HeardWord heard) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: heard.unsure
        ? BoxDecoration(
            color: AppColors.peach,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.border),
          )
        : null,
    child: Text(
      heard.unsure ? '${heard.word} ?' : heard.word,
      style: const TextStyle(fontSize: 18, color: AppColors.textHeading),
    ),
  );

  List<Widget> _content() {
    const note = TextStyle(fontSize: 14, color: AppColors.textMuted);
    final words = widget.recording.transcript;
    if (words != null) {
      return [
        if (words.isEmpty)
          const Text(
            'No words were heard in this recording.',
            style: TextStyle(fontSize: 16, color: AppColors.textHeading),
          )
        else
          Wrap(
            spacing: 2,
            runSpacing: 6,
            children: [for (final word in words) _word(word)],
          ),
        const SizedBox(height: 10),
        const Text(
          'Please check these words against the passage and what you heard. '
          'They are written by a computer: it can mishear, and may correct a '
          'word the child misread. A word marked ? is one it was unsure of.',
          style: note,
        ),
      ];
    }
    if (_working) {
      return const [
        Text('Turning the recording into words…', style: note),
        SizedBox(height: 10),
        LinearProgressIndicator(),
      ];
    }
    if (!widget.allowed) {
      return const [
        Text(
          'The parent or guardian has not consented to speech to text. '
          'It can be switched on in the child\'s profile.',
          style: note,
        ),
      ];
    }
    return [
      if (_error != null) ...[
        Text(
          _error!,
          style: const TextStyle(fontSize: 14, color: AppColors.danger),
        ),
        const SizedBox(height: 10),
      ],
      OutlinedButton.icon(
        onPressed: _convert,
        icon: const Icon(Icons.subtitles_outlined, size: 20),
        label: Text(_error == null ? 'Show the words' : 'Try again'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surfaceWhite,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.border, width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Words heard',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ..._content(),
      ],
    ),
  );
}
