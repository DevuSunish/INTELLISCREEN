import 'package:flutter/material.dart';

import '../models/adaptive.dart';
import '../models/child_record.dart';
import '../models/json_utils.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'adaptive_test_screen.dart';
import 'children_screen.dart';

/// The Adaptive tab: new short tests for each child, and how their levels
/// change. With many children it is a list first, and each opens a page.
class AdaptiveScreen extends StatefulWidget {
  const AdaptiveScreen({super.key, this.child});

  /// Set on the page opened from the list.
  final ChildRecord? child;

  @override
  State<AdaptiveScreen> createState() => _AdaptiveScreenState();
}

class _AdaptiveScreenState extends State<AdaptiveScreen> {
  int? _childId;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.cream,
    appBar: widget.child == null
        ? null
        : AppBar(title: Text(widget.child!.name)),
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
    final list = widget.child == null && children.length > 4;
    return [
      if (widget.child == null)
        const Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: 18),
                child: HighlightHeadline('Adaptive', highlight: 'tests'),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(right: 22),
              child: Mascot(
                size: 108,
                acts: [MascotAct.think, MascotAct.write, MascotAct.read],
              ),
            ),
          ],
        ),
      if (childrenStore.state == LoadState.error ||
          childrenStore.adaptiveError != null)
        LoadErrorCard(
          title: 'Could not load the adaptive tests',
          message:
              childrenStore.error ??
              childrenStore.adaptiveError ??
              'Unknown error',
          onRetry: childrenStore.load,
        )
      else if (children.isEmpty && childrenStore.state != LoadState.ready)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (children.isEmpty)
        const _Note('Add a child first. Their tests then appear here.')
      else if (list)
        _list(children)
      else ...[
        if (widget.child == null && children.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in children)
                  ChoiceChip(
                    label: Text(c.name),
                    selected: c.backendId == _chosen(children).backendId,
                    onSelected: (_) => setState(() => _childId = c.backendId),
                  ),
              ],
            ),
          ),
        ..._tests(_chosen(children)),
      ],
    ];
  }

  ChildRecord _chosen(List<ChildRecord> children) =>
      widget.child ??
      children.where((c) => c.backendId == _childId).firstOrNull ??
      children.first;

  /// Children with new tests first.
  Widget _list(List<ChildRecord> children) {
    int fresh(ChildRecord c) => childrenStore.adaptiveFor(c)?.open.length ?? 0;
    final sorted = [
      ...children.where((c) => fresh(c) > 0),
      ...children.where((c) => fresh(c) == 0),
    ];
    return InkCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, c) in sorted.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            ListTile(
              title: Text(
                c.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                fresh(c) > 0
                    ? '${c.grade} • ${c.ageLabel}'
                    : childrenStore.adaptiveFor(c)?.screened ?? false
                    ? 'Done for today'
                    : 'Finish a screening first',
              ),
              trailing: fresh(c) > 0
                  ? InkChip('${fresh(c)} new', color: AppColors.spark)
                  : const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AdaptiveScreen(child: c),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _tests(ChildRecord child) {
    final adaptive = childrenStore.adaptiveFor(child);
    if (adaptive == null) return const [LinearProgressIndicator()];
    if (!adaptive.screened) {
      return [
        _Note(
          'New tests appear here when ${child.name} has finished a screening.',
        ),
      ];
    }
    return [
      if (adaptive.open.isEmpty)
        const _Note('All done for today! New tests come tomorrow.')
      else ...[
        _heading('New tests'),
        for (final skill in adaptive.open)
          InkCard(
            color: skill.color,
            margin: const EdgeInsets.only(bottom: 14),
            onTap: () => _start(child, skill),
            child: Row(
              children: [
                Icon(skill.icon, size: 30, color: AppColors.navy),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        skill.title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${skill.about} • 8 questions',
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.play_circle_fill_rounded, size: 34),
              ],
            ),
          ),
      ],
      if (adaptive.done.isNotEmpty) ...[
        const SizedBox(height: 10),
        _heading('Levels over time'),
        for (final skill in AdaptiveSkill.values)
          if (adaptive.done.where((d) => d.skill == skill).toList()
              case final done when done.isNotEmpty)
            _Levels(skill: skill, done: done),
        const Text(
          'A level is a step of difficulty in this practice. It is not a '
          'diagnosis and does not change the screening.',
          style: TextStyle(fontSize: 13, color: AppColors.textMuted),
        ),
      ],
    ];
  }

  Future<void> _start(ChildRecord child, AdaptiveSkill skill) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdaptiveTestScreen(child: child, skill: skill),
      ),
    );
    await childrenStore.load();
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    ),
  );
}

/// Where a child is in one skill, and the tests that led there.
class _Levels extends StatelessWidget {
  const _Levels({required this.skill, required this.done});

  final AdaptiveSkill skill;
  final List<AdaptiveResult> done;

  static const _count = 5;

  @override
  Widget build(BuildContext context) {
    final last = done.last;
    final path = [done.first.startLevel, for (final d in done) d.endLevel];
    final shown = path.length > 6 ? path.sublist(path.length - 6) : path;
    return InkCard(
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  skill.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                'Level ${last.endLevel} of $_count',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 1; i <= _count; i++)
                  Expanded(
                    child: Container(
                      height: 12,
                      margin: EdgeInsets.only(right: i == _count ? 0 : 5),
                      decoration: BoxDecoration(
                        color: i <= last.endLevel
                            ? AppColors.primaryBtn
                            : AppColors.surfaceWhite,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.border, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Levels so far: ${shown.join(', then ')}',
            style: const TextStyle(fontSize: 14),
          ),
          Text(
            'Last test ${formatDate(last.date)}: ${last.correct} of '
            '${last.questions} right',
            style: const TextStyle(fontSize: 13.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => InkCard(
    color: AppColors.spark,
    child: Text(text, style: const TextStyle(fontSize: 16, height: 1.45)),
  );
}
