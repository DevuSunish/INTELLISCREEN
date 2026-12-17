import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../models/child_record.dart';
import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../services/child_names.dart';
import '../services/report_pdf.dart';
import '../theme/app_colors.dart';

/// For the parent: invite an assessor, remove one, or share a PDF report.
class SharingCard extends StatefulWidget {
  const SharingCard({super.key, required this.child});

  final ChildRecord child;

  @override
  State<SharingCard> createState() => _SharingCardState();
}

class _SharingCardState extends State<SharingCard> {
  final _api = ChildApiService();
  List<Assessor> _assessors = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadAssessors();
  }

  Future<void> _loadAssessors() async {
    try {
      final assessors = await _api.getAssessors(widget.child.backendId);
      if (mounted) setState(() => _assessors = assessors);
    } on ApiException {
      // The list stays as it was; the buttons report their own errors.
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite() => _run(() async {
    final link = linkWithName(
      await _api.createInvite(widget.child.backendId),
      widget.child.hasName ? widget.child.name : null,
    );
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Invitation link'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Send this to your assessor. In the app, they tap Children, then '
              '"Use invitation", and paste it. It works once, for 7 days.',
            ),
            const SizedBox(height: 12),
            SelectableText(link),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              if (context.mounted) Navigator.of(context).pop();
              messenger.showSnackBar(
                const SnackBar(content: Text('Link copied.')),
              );
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy link'),
          ),
        ],
      ),
    );
  });

  Future<void> _remove(Assessor assessor) => _run(() async {
    await _api.removeAssessor(widget.child.backendId, assessor.id);
    await _loadAssessors();
  });

  Future<void> _shareReport() => _run(() async {
    final progress = await _api.getProgress(widget.child.backendId);
    final responses = {
      for (final record in progress.history)
        record.id: await _api.getResponses(record.id),
    };
    final bytes = await buildScreeningReport(
      widget.child,
      progress,
      responses: responses,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'intelliscreen-${widget.child.participantCode}.pdf',
    );
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppColors.surfaceWhite,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Sharing',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textHeading,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : _invite,
              icon: const Icon(Icons.link_rounded),
              label: const Text('Invite assessor'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _shareReport,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Share PDF report'),
            ),
            for (final assessor in _assessors)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.assignment_ind_rounded),
                title: Text(assessor.name ?? assessor.email),
                subtitle: Text(assessor.email),
                trailing: TextButton(
                  onPressed: _busy ? null : () => _remove(assessor),
                  child: const Text('Remove'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
