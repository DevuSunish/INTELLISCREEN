import 'dart:async';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../models/adaptive.dart';
import '../models/child_record.dart';
import '../models/json_utils.dart';
import '../models/screening_changes.dart';
import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import '../widgets/skill_levels.dart';
import 'assessment_record_screen.dart';
import 'children_screen.dart' show LoadErrorCard;
import 'pastel_tile.dart';
import 'report_screen.dart';

/// One child's progress in one place: the full report, what changed between
/// screenings, the adaptive levels, and the previous reports.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key, this.child});

  /// The child an assessor picked from the list. For a parent this is null and
  /// the child is chosen at the top, if there is more than one.
  final ChildRecord? child;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  late int? _childId = widget.child?.backendId;
  bool _sharing = false;

  Future<void> _shareReport(ChildRecord child) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sharing = true);
    try {
      await Printing.sharePdf(
        bytes: await loadReport(child),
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
    // Opened from the list it needs a way back; as a tab it does not.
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
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: 18),
              child: HighlightHeadline('Progress &', highlight: 'Report'),
            ),
          ),
          // Stands on the card below, and waves for each child chosen.
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Mascot(
              key: ValueKey(child?.backendId),
              size: 108,
              mood: MascotMood.excited,
              acts: const [MascotAct.wave, MascotAct.draw],
            ),
          ),
        ],
      ),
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
        if (childrenStore.progressFor(child) case final progress?
            when comparableScreenings(progress).isNotEmpty) ...[
          const _Heading('Progress over time'),
          _Changes(
            key: ValueKey(
              '${child.backendId} '
              '${[for (final a in comparableScreenings(progress)) a.id]}',
            ),
            screenings: comparableScreenings(progress),
          ),
          const SizedBox(height: 24),
        ],
        ..._levels(child),
        const _Heading('Previous reports'),
        ..._screenings(child),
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
          if (canSeeReport(child)) ...[
            ElevatedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReportScreen(child: child),
                ),
              ),
              icon: const Icon(Icons.description_outlined, size: 20),
              label: const Text('View full report'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _sharing ? null : () => _shareReport(child),
              icon: const Icon(Icons.share_outlined, size: 20),
              label: Text(_sharing ? 'Preparing…' : 'Share PDF report'),
            ),
          ] else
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

  /// The levels from the adaptive tests, and how much was trained.
  List<Widget> _levels(ChildRecord child) {
    final adaptive = childrenStore.adaptiveFor(child);
    if (adaptive == null || adaptive.done.isEmpty && adaptive.trained.isEmpty) {
      return const [];
    }
    return [
      const _Heading('Tests and training'),
      for (final skill in AdaptiveSkill.values)
        if ((
              [...adaptive.done.where((d) => d.skill == skill)],
              [...adaptive.trained.where((d) => d.skill == skill)],
            )
            case (final done, final trained)
            when done.isNotEmpty || trained.isNotEmpty)
          SkillLevels(skill: skill, done: done, trained: trained),
      const Text(
        'A level is a step of difficulty in the Adaptive tab. It is not a '
        'diagnosis and does not change the screening.',
        style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
      ),
      const SizedBox(height: 24),
    ];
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
            '${sessionLabel(record.session)} • ${record.status.label}',
            '${record.finishedActivityCount} of '
                '${ScreeningActivities.all.length} modules',
          ],
          tag: record.status == AssessmentStatus.inProgress
              ? 'Tap to see answers so far'
              : canSeeReport(child)
              ? 'Tap to see answers and report'
              : 'Tap to see answers',
          onTap: record.ageGroup == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AssessmentRecordScreen(
                      assessment: record,
                      child: canSeeReport(child) ? child : null,
                    ),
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
        const Mascot(size: 110, acts: [MascotAct.drink]),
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

/// The same measures of each finished screening, side by side.
class _Changes extends StatefulWidget {
  const _Changes({super.key, required this.screenings});

  final List<AssessmentSummary> screenings;

  @override
  State<_Changes> createState() => _ChangesState();
}

class _ChangesState extends State<_Changes> {
  List<ScreeningSeries>? _series;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final api = ChildApiService();
    try {
      final data = await Future.wait([
        for (final a in widget.screenings)
          () async {
            final (responses, recordings) = await (
              api.getResponses(a.id),
              api.getRecordings(a.id),
            ).wait;
            return ScreeningData(a, responses, recordings);
          }(),
      ]);
      if (mounted) setState(() => _series = screeningSeries(data));
    } on ParallelWaitError catch (error) {
      final (first, second) = error.errors as (AsyncError?, AsyncError?);
      _failed((first ?? second)?.error);
    }
  }

  void _failed(Object? error) {
    if (error is! ApiException) {
      throw error ?? StateError('Could not load the screenings');
    }
    if (mounted) setState(() => _error = error.message);
  }

  @override
  Widget build(BuildContext context) {
    if (_error case final error?) {
      return LoadErrorCard(
        title: 'Could not load the progress',
        message: error,
        onRetry: _load,
      );
    }
    final series = _series;
    if (series == null) return const LinearProgressIndicator();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in series)
          InkCard(
            margin: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkChip(s.title, color: AppColors.lavender),
                const SizedBox(height: 8),
                Text(
                  s.dates.length == 1
                      ? 'First screening on ${formatDate(s.dates.single)}. '
                            'Changes appear after this session is completed '
                            'again.'
                      : s.dates.map(formatDate).join('  →  '),
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted,
                  ),
                ),
                for (final measure in s.measures) _measure(measure),
                if (s.measures.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text('Every module was skipped.'),
                  ),
              ],
            ),
          ),
        const Text(
          'Only screenings with the same questions are compared. A change is '
          'not a diagnosis; practice and how the child feels that day also '
          'matter.',
          style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _measure(Measure measure) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(measure.title, style: const TextStyle(fontSize: 14)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              measure.values.map(measure.show).join('  →  '),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            if (measure.change case final change?)
              InkChip(change, color: AppColors.surfaceSky),
          ],
        ),
      ],
    ),
  );
}
