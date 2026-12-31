import 'package:flutter/material.dart';

import '../models/adaptive.dart';
import '../models/child_record.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'adaptive_test_screen.dart';
import 'children_screen.dart';

/// The Adaptive tab: new short tests for each child, and training for every
/// skill at any time. How the levels change is in Progress. With many children it is a list first, and each opens a page.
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
                child: HighlightHeadline('Tests &', highlight: 'training'),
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
      if (!adaptiveReady)
        const _Note(
          'Coming soon: short tests that follow the child\'s level, and '
          'training. For now, screenings are on Home and results are in '
          'Progress.',
        )
      else if (childrenStore.state == LoadState.error ||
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
                    : 'Training only, no screening yet',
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
    return [
      _heading('New tests'),
      if (!adaptive.screened)
        _Note(
          'New tests appear here when ${child.name} has finished a screening. '
          'Training is open now.',
        )
      else if (adaptive.open.isEmpty)
        const _Note(
          'All done for today! New tests come tomorrow. Training is always '
          'open.',
        )
      else
        for (final skill in adaptive.open)
          _SkillCard(
            skill: skill,
            text: '${skill.about} • 8 questions',
            icon: Icons.play_circle_fill_rounded,
            onTap: () => _start(child, skill),
          ),
      const SizedBox(height: 12),
      _heading('Training'),
      const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text(
          'Practise with help, as often as you like. The next test uses other '
          'questions.',
          style: TextStyle(fontSize: 14, height: 1.4),
        ),
      ),
      for (final skill in AdaptiveSkill.values)
        _SkillCard(
          key: ValueKey('train ${skill.name}'),
          skill: skill,
          title: 'Train: ${skill.title}',
          text: switch (adaptive.levelOf(skill)) {
            final level? => 'Level $level of 5',
            null => skill.about,
          },
          icon: Icons.fitness_center_rounded,
          onTap: () => _start(child, skill, training: true),
        ),
    ];
  }

  Future<void> _start(
    ChildRecord child,
    AdaptiveSkill skill, {
    bool training = false,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            AdaptiveTestScreen(child: child, skill: skill, training: training),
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

class _SkillCard extends StatelessWidget {
  const _SkillCard({
    super.key,
    required this.skill,
    required this.text,
    required this.icon,
    required this.onTap,
    this.title,
  });

  final AdaptiveSkill skill;
  final String? title;
  final String text;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkCard(
    color: skill.color,
    margin: const EdgeInsets.only(bottom: 14),
    onTap: onTap,
    child: Row(
      children: [
        Icon(skill.icon, size: 30, color: AppColors.navy),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title ?? skill.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(text, style: const TextStyle(fontSize: 13.5)),
            ],
          ),
        ),
        Icon(icon, size: 32, color: AppColors.navy),
      ],
    ),
  );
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
