import 'package:flutter/material.dart';

import '../models/child_record.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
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
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _stat(
                            loaded
                                ? '${childrenStore.completedAssessmentCount} Completed'
                                : '—',
                            'Assessments',
                            Icons.check_circle_outline_rounded,
                            AppColors.pink,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _stat(
                            loaded
                                ? '${childrenStore.inProgressAssessmentCount} Open'
                                : '—',
                            'In Progress',
                            Icons.pending_outlined,
                            AppColors.lavender,
                          ),
                        ),
                      ],
                    ),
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

  Widget _stat(String value, String title, IconData icon, Color tint) {
    return InkCard(
      color: tint,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 26, color: AppColors.navy),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          Text(
            title,
            style: const TextStyle(fontSize: 12.5, color: AppColors.navy),
          ),
        ],
      ),
    );
  }

  Widget _newAssessment() {
    return InkCard(
      color: AppColors.spark,
      onTap: onNewAssessment,
      child: const Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'New Assessment',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Choose a child to start or resume a structured screening session.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 12),
          CircleAvatar(
            radius: 24,
            backgroundColor: AppColors.primaryBtn,
            child: Icon(
              Icons.arrow_forward_rounded,
              color: AppColors.surfaceWhite,
            ),
          ),
        ],
      ),
    );
  }
}
