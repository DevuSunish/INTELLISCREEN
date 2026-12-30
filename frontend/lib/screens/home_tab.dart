import 'package:flutter/material.dart';

import '../models/child_record.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'assessment_workflow_screen.dart';
import 'child_profile_screen.dart';
import 'children_screen.dart';
import 'offline_banner.dart';

/// A parent's home page: each child with one button to start or continue a
/// screening. Assessors have [ChildrenScreen] instead.
class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.name});

  final String name;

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
                      for (final (i, child) in children.indexed)
                        _childCard(context, i, child),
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
                  Text(
                    'Welcome back, $name!',
                    style: const TextStyle(
                      fontSize: 22,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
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

  Widget _firstChild(BuildContext context) => InkCard(
    color: AppColors.spark,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Add your child',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Create a profile to start the first screening.',
          style: TextStyle(fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: () => addChild(context, isAssessor: false),
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
          label: const Text('Add child'),
        ),
      ],
    ),
  );

  Widget _childrenHeading(BuildContext context, int count) => Row(
    children: [
      Expanded(
        child: Text(
          count == 1 ? 'Your child' : 'Your children',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      TextButton.icon(
        onPressed: () => addChild(context, isAssessor: false),
        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
        label: const Text('Add child'),
      ),
    ],
  );

  /// Tap the card for the child's details; the button goes to the screening.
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
                    // "Continue" already says that a screening is open.
                    if (!open) ...[
                      const SizedBox(height: 4),
                      Text(
                        progress?.statusSummary ?? 'Status unavailable',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                semanticLabel: 'Child details',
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
}
