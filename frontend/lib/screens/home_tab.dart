import 'package:flutter/material.dart';

import '../models/child_record.dart';
import '../theme/app_colors.dart';
import 'children_screen.dart' show LoadErrorCard;

/// The home page: welcome card, saved screening counts and New Assessment.
class HomeTab extends StatelessWidget {
  const HomeTab({
    super.key,
    required this.name,
    required this.email,
    required this.roleTitle,
    required this.onNewAssessment,
  });

  final String name;
  final String email;
  final String roleTitle;
  final VoidCallback onNewAssessment;

  static const _softShadow = [
    BoxShadow(color: AppColors.shadow, blurRadius: 24, offset: Offset(0, 8)),
  ];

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
              return ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 20,
                ),
                children: [
                  _welcome(),
                  const SizedBox(height: 24),
                  const Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Screening Overview',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textHeading,
                        ),
                      ),
                      Text(
                        '(Saved Data)',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _stat(
                    loaded
                        ? '${childrenStore.completedAssessmentCount} Completed'
                        : '—',
                    'Assessments',
                    Icons.check_circle_outline_rounded,
                  ),
                  const SizedBox(height: 8),
                  _stat(
                    loaded
                        ? '${childrenStore.inProgressAssessmentCount} Open'
                        : '—',
                    'In Progress',
                    Icons.pending_outlined,
                  ),
                  if (childrenStore.state == LoadState.error) ...[
                    const SizedBox(height: 12),
                    LoadErrorCard(
                      title: 'Could not load saved data',
                      message: childrenStore.error ?? 'Unknown error',
                      onRetry: childrenStore.load,
                    ),
                  ],
                  const SizedBox(height: 20),
                  _newAssessment(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _welcome() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryBtn,
        borderRadius: BorderRadius.circular(24),
        boxShadow: _softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceWhite.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              roleTitle,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.surfaceWhite,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Welcome back, $name!',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: AppColors.surfaceWhite,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            email,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.surfaceWhite,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String value, String title, IconData icon) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.bgPage,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 18, color: AppColors.primaryBtn),
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textHeading,
              ),
            ),
            Text(
              title,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _newAssessment() {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onNewAssessment,
        borderRadius: BorderRadius.circular(24),
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.add_task_rounded,
                color: AppColors.primaryBtn,
                size: 32,
              ),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New Assessment',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textHeading,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Choose a child to start or resume a structured screening session.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
