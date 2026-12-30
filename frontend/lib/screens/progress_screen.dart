import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../models/child_record.dart';
import '../models/json_utils.dart';
import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../services/report_pdf.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'assessment_record_screen.dart';
import 'children_screen.dart' show LoadErrorCard;
import 'pastel_tile.dart';

/// One child's progress in one place: saved screenings and the PDF report.
/// Adaptive progress tracking will be added here.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key, this.child});

  /// The child to show, when opened from their page. As a tab this is null and
  /// a child is chosen at the top, if there is more than one.
  final ChildRecord? child;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  late int? _childId = widget.child?.backendId;
  bool _sharing = false;

  Future<void> _shareReport(ChildRecord child) async {
    final messenger = ScaffoldMessenger.of(context);
    final api = ChildApiService();
    setState(() => _sharing = true);
    try {
      final progress = await api.getProgress(child.backendId);
      final responses = {
        for (final record in progress.history)
          record.id: await api.getResponses(record.id),
      };
      final bytes = await buildScreeningReport(
        child,
        progress,
        responses: responses,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'intelliscreen-${child.participantCode}.pdf',
      );
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.pageLilac,
    // Opened from a child's page it needs a way back; as a tab it does not.
    appBar: widget.child == null ? null : AppBar(),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListenableBuilder(
            listenable: childrenStore,
            builder: (context, _) => RefreshIndicator(
              onRefresh: childrenStore.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: _content(),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _content() {
    final children = childrenStore.children;
    final child =
        children.where((c) => c.backendId == _childId).firstOrNull ??
        widget.child ??
        children.firstOrNull;
    return [
      const HighlightHeadline('Progress &', highlight: 'Report'),
      const SizedBox(height: 18),
      if (childrenStore.state == LoadState.error) ...[
        LoadErrorCard(
          title: 'Could not load saved data',
          message: childrenStore.error ?? 'Unknown error',
          onRetry: childrenStore.load,
        ),
        const SizedBox(height: 16),
      ],
      if (child == null) ...[
        if (childrenStore.state == LoadState.ready)
          const _Empty('Add a child on Home to see their progress here.')
        else if (childrenStore.state != LoadState.error)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          ),
      ] else ...[
        if (widget.child == null && children.length > 1) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in children)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c.name),
                      selected: c.backendId == child.backendId,
                      onSelected: (_) => setState(() => _childId = c.backendId),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        _report(child),
        const SizedBox(height: 24),
        const _Heading('Screenings'),
        ..._screenings(child),
        const SizedBox(height: 8),
        const _AdaptiveCard(),
      ],
    ];
  }

  Widget _report(ChildRecord child) {
    final progress = childrenStore.progressFor(child);
    return InkCard(
      color: AppColors.spark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            child.name,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              InkChip('${progress?.completedAssessments ?? '–'} completed'),
              InkChip('${progress?.inProgressAssessments ?? '–'} in progress'),
            ],
          ),
          const SizedBox(height: 14),
          // The report belongs to the parent; demo profiles have none.
          if (child.isOwner && !child.isDemoRecord)
            ElevatedButton.icon(
              onPressed: _sharing ? null : () => _shareReport(child),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
              label: Text(_sharing ? 'Preparing…' : 'Share PDF report'),
            )
          else
            Text(
              child.isDemoRecord
                  ? 'Reports are not made for sample children.'
                  : 'Only the parent can share the PDF report.',
              style: const TextStyle(fontSize: 14),
            ),
        ],
      ),
    );
  }

  List<Widget> _screenings(ChildRecord child) {
    final history = childrenStore.progressFor(child)?.history;
    if (history == null) return const [];
    if (history.isEmpty) {
      return const [_Empty('No screenings yet. Start one on Home.')];
    }
    return [
      for (final (i, record) in history.indexed)
        PastelTile(
          index: i,
          icon: record.status == AssessmentStatus.inProgress
              ? Icons.pending_outlined
              : Icons.check_circle_outline_rounded,
          title: formatDate(record.createdAt),
          lines: [
            record.status.label,
            '${record.finishedActivityCount} of '
                '${ScreeningActivities.all.length} modules',
          ],
          tag: record.status == AssessmentStatus.inProgress
              ? 'Tap to see answers so far'
              : 'Tap to see answers',
          onTap: record.ageGroup == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AssessmentRecordScreen(assessment: record),
                  ),
                ),
        ),
    ];
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Column(
      children: [
        const Mascot(size: 110, mood: MascotMood.calm),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted),
        ),
      ],
    ),
  );
}

/// Marks the place of a feature that does not exist yet.
class _AdaptiveCard extends StatelessWidget {
  const _AdaptiveCard();

  @override
  Widget build(BuildContext context) => const InkCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkChip('In development', icon: Icons.construction_rounded),
        SizedBox(height: 10),
        Text(
          'Adaptive progress tracking',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        SizedBox(height: 4),
        Text(
          'This will follow how the child changes from one screening to the '
          'next.',
          style: TextStyle(fontSize: 14, color: AppColors.textMuted),
        ),
      ],
    ),
  );
}
