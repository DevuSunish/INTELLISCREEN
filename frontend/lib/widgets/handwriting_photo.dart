import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../theme/app_colors.dart';

/// One handwriting task's photo: shown when there is one (tap to enlarge),
/// with buttons to take, replace and delete it.
class HandwritingPhoto extends StatefulWidget {
  const HandwritingPhoto({
    super.key,
    required this.title,
    required this.version,
    required this.load,
    this.waiting = false,
    this.onPick,
    this.onDelete,
  });

  final String title;

  /// Changes whenever the photo does; null when there is no photo.
  final Object? version;
  final Future<Uint8List> Function() load;

  /// Still on this device, waiting for the internet.
  final bool waiting;

  /// Null when photos cannot be added now.
  final Future<void> Function({required bool camera})? onPick;
  final Future<void> Function()? onDelete;

  @override
  State<HandwritingPhoto> createState() => _HandwritingPhotoState();
}

class _HandwritingPhotoState extends State<HandwritingPhoto> {
  Uint8List? _bytes;
  String? _error;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(HandwritingPhoto old) {
    super.didUpdateWidget(old);
    if (old.version != widget.version) _load();
  }

  Future<void> _load() async {
    final version = widget.version;
    _bytes = null;
    _error = null;
    if (version == null) return;
    Uint8List? bytes;
    String? error;
    try {
      bytes = await widget.load();
    } on ApiException catch (e) {
      error = e.message;
    }
    if (!mounted || version != widget.version) return;
    setState(() {
      _bytes = bytes;
      _error = error;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _working = true);
    try {
      await action();
    } on ApiException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          content: Text(error.message),
        ),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this photo?'),
        content: const Text(
          'It is removed from the database and cannot be brought back.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep Photo'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete Photo'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _run(widget.onDelete!);
  }

  void _enlarge(Uint8List bytes) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: SafeArea(
          child: InteractiveViewer(
            maxScale: 6,
            child: Center(child: Image.memory(bytes)),
          ),
        ),
      ),
    ),
  );

  Widget _picture() {
    final bytes = _bytes;
    if (bytes != null) {
      return Semantics(
        button: true,
        label: 'Enlarge the ${widget.title} photo',
        child: GestureDetector(
          onTap: () => _enlarge(bytes),
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                const Center(child: Text('The photo cannot be shown.')),
          ),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: TextButton.icon(
          onPressed: () {
            setState(() => _error = null);
            _load();
          },
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Could not load the photo. Retry'),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator());
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = widget.version != null;
    final small = ButtonStyle(
      minimumSize: WidgetStateProperty.all(const Size(0, 46)),
    );
    final pick = widget.onPick;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (hasPhoto)
          Container(
            height: 200,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.surfaceSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border, width: 1.5),
            ),
            child: _picture(),
          )
        else
          const Text(
            'No photo yet',
            style: TextStyle(color: AppColors.textMuted),
          ),
        if (widget.waiting) ...[
          const SizedBox(height: 6),
          const Text(
            'Kept on this device. It uploads when the internet is back.',
            style: TextStyle(fontSize: 13, color: AppColors.textMuted),
          ),
        ],
        if (_working) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        if (pick != null || (hasPhoto && widget.onDelete != null)) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (pick != null) ...[
                ElevatedButton.icon(
                  style: small,
                  onPressed: _working
                      ? null
                      : () => _run(() => pick(camera: true)),
                  icon: const Icon(Icons.photo_camera_rounded, size: 20),
                  label: Text(hasPhoto ? 'Retake' : 'Take photo'),
                ),
                OutlinedButton.icon(
                  style: small,
                  onPressed: _working
                      ? null
                      : () => _run(() => pick(camera: false)),
                  icon: const Icon(Icons.photo_library_outlined, size: 20),
                  label: const Text('Gallery'),
                ),
              ],
              if (hasPhoto && widget.onDelete != null)
                TextButton.icon(
                  style: small,
                  onPressed: _working ? null : _confirmDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.danger,
                  ),
                  label: const Text(
                    'Delete',
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
