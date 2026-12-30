import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../services/child_api_service.dart';
import '../services/offline_outbox.dart';

/// Shows "N changes waiting to upload" while the tablet holds offline work,
/// and keeps trying to send it. Shows nothing when everything is uploaded.
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({super.key, this.outbox, this.api});

  final OfflineOutbox? outbox;
  final ChildApiService? api;

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  late final OfflineOutbox _outbox = widget.outbox ?? OfflineOutbox.shared;
  late final ChildApiService _api = widget.api ?? ChildApiService();
  Timer? _timer;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _outbox.restore();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _send());
    _send();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || _outbox.pending.value == 0) return;
    setState(() => _sending = true);
    try {
      await _outbox.flush(_api);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    if (mounted && _outbox.dropped.isNotEmpty) {
      final message = _outbox.dropped.join('\n');
      _outbox.dropped.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Some saved changes were refused by the server: $message',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _outbox.pending,
      builder: (context, count, _) {
        if (count == 0) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.peach,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border, width: 1.5),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 18,
                color: AppColors.streakSub,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$count change${count == 1 ? '' : 's'} waiting to upload',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.streakSub,
                  ),
                ),
              ),
              TextButton(
                onPressed: _sending ? null : _send,
                child: Text(_sending ? 'Sending...' : 'Retry now'),
              ),
            ],
          ),
        );
      },
    );
  }
}
