import 'package:flutter/material.dart';

import '../models/child_record.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'assessment_workflow_screen.dart';
import 'child_profile_screen.dart';
import 'children_screen.dart';
import 'offline_banner.dart';

/// The home page: each child with one button to start or continue a screening,
/// and the saved screening counts.
class HomeTab extends StatelessWidget {
  const HomeTab({
    super.key,
    required this.name,
    required this.email,
    required this.roleTitle,
    required this.isAssessor,
    required this.onShowProgress,
  });

  final String name;
  final String email;
  final String roleTitle;

  /// An assessor adds children by invitation; a parent creates them.
  final bool isAssessor;
  final VoidCallback onShowProgress;

  /// More children than this are listed on their own page.
  static const _shown = 4;

  Future<void> _screen(BuildContext context, ChildRecord child) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AssessmentWorkflowScreen(child: child)),
    );
    await childrenStore.load();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListenableBuilder(
            listenable: childrenStore,
            builder: (context, _) {
              final loaded = childrenStore.state == LoadState.ready;
              final children = childrenStore.children;
              return RefreshIndicator(
                onRefresh: childrenStore.load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 20,
                  ),
                  children: [
                    const OfflineBanner(),
                    _welcome(),
                    const SizedBox(height: 20),
                    if (childrenStore.state == LoadState.error)
                      LoadErrorCard(
                        title: 'Could not load saved data',
                        message: childrenStore.error ?? 'Unknown error',
                        onRetry: childrenStore.load,
                      )
                    else if (children.isEmpty && !loaded)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (children.isEmpty)
                      _firstChild(context),
                    if (children.isNotEmpty) ...[
                      _childrenHeading(context, children.length),
                      const SizedBox(height: 10),
                      for (final (i, child) in children.take(_shown).indexed)
                        _childCard(context, i, child),
                      if (children.length > _shown)
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ChildrenScreen(isAssessor: isAssessor),
                            ),
                          ),
                          child: Text('See all ${children.length} children'),
                        ),
                      const SizedBox(height: 12),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _stat(
                                '${childrenStore.completedAssessmentCount}',
                                'Completed',
                                Icons.check_circle_outline_rounded,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: _stat(
                                '${childrenStore.inProgressAssessmentCount}',
                                'In progress',
                                Icons.pending_outlined,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _welcome() {
    return InkCard(
      color: AppColors.primary,
      padding: const EdgeInsets.fromLTRB(18, 18, 12, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkChip(roleTitle, color: AppColors.spark),
                  const SizedBox(height: 12),
                  Text(
                    'Welcome back, $name!',
                    style: const TextStyle(
                      fontSize: 22,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: AppColors.surfaceWhite,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    email,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.surfaceWhite,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Peeks over the bottom edge of the card.
          const Align(
            widthFactor: 1,
            heightFactor: 0.8,
            alignment: Alignment.topCenter,
            child: Mascot(size: 104, mood: MascotMood.excited),
          ),
        ],
      ),
    );
  }

  String get _addLabel => isAssessor ? 'Use invitation' : 'Add child';
  IconData get _addIcon =>
      isAssessor ? Icons.link_rounded : Icons.person_add_alt_1_rounded;

  Widget _firstChild(BuildContext context) => InkCard(
    color: AppColors.spark,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isAssessor ? 'Add your first child' : 'Add your child',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          isAssessor
              ? 'Ask a parent for an invitation link, then paste it here.'
              : 'Create a profile to start the first screening.',
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: () => addChild(context, isAssessor: isAssessor),
          icon: Icon(_addIcon, size: 20),
          label: Text(_addLabel),
        ),
      ],
    ),
  );

  Widget _childrenHeading(BuildContext context, int count) => Row(
    children: [
      Expanded(
        child: Text(
          isAssessor
              ? 'Children'
              : count == 1
              ? 'Your child'
              : 'Your children',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      TextButton.icon(
        onPressed: () => addChild(context, isAssessor: isAssessor),
        icon: Icon(_addIcon, size: 18),
        label: Text(_addLabel),
      ),
    ],
  );

  /// Tap the card for the child's page; the button goes straight to screening.
  Widget _childCard(BuildContext context, int index, ChildRecord child) {
    const tints = [AppColors.spark, AppColors.pink, AppColors.peach];
    final progress = childrenStore.progressFor(child);
    final open = (progress?.inProgressAssessments ?? 0) > 0;
    return InkCard(
      margin: const EdgeInsets.only(bottom: 16),
      color: tints[index % tints.length],
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChildProfileScreen(child: child),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      child.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${child.grade} • ${child.ageLabel}',
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 10),
                    InkChip(progress?.statusSummary ?? 'Status unavailable'),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                semanticLabel: 'Open profile',
              ),
            ],
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () => _screen(context, child),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward_rounded, size: 20),
            label: Text(open ? 'Continue Assessment' : 'New Assessment'),
          ),
        ],
      ),
    );
  }

  Widget _stat(String value, String title, IconData icon) => InkCard(
    onTap: onShowProgress,
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        Icon(icon, size: 24, color: AppColors.navy),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(title, style: const TextStyle(fontSize: 12.5)),
            ],
          ),
        ),
      ],
    ),
  );
}
