import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/celebration.dart';
import '../widgets/ink_card.dart';
import '../models/child_record.dart';
import '../services/api_client.dart';
import '../state/assessment_controller.dart';
import 'assessment_modules.dart';
import 'offline_banner.dart';

/// One module: the protocol content for the age group and session, and the
/// controls to record it. Everything is saved to the backend as it happens.
/// No scores, results or diagnoses are produced.
class ActivityDetailScreen extends StatelessWidget {
  final AssessmentController controller;
  final AssessmentActivity activity;

  const ActivityDetailScreen({
    super.key,
    required this.controller,
    required this.activity,
    this.onNext,
  });

  /// Opens the module after this one.
  final void Function(AssessmentActivity next)? onNext;

  /// Saves the new status of this module, then confirms it.
  Future<void> _setStatus(
    BuildContext context,
    ActivityStatus newStatus,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await controller.setActivityStatus(activity.id, newStatus);
    } on ApiException catch (error) {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
          content: Text('Could not save module status: $error'),
        ),
      );
      return;
    }

    if (newStatus == ActivityStatus.completed) {
      if (!navigator.mounted) return;
      final next = controller.activities
          .where(
            (a) => switch (controller.statusOf(a.id)) {
              ActivityStatus.completed || ActivityStatus.skipped => false,
              _ => true,
            },
          )
          .firstOrNull;
      await navigator.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ModuleDoneScreen(
            title: activity.title,
            next: next?.title,
            onNext: next == null ? null : () => onNext?.call(next),
          ),
        ),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: AppColors.primaryBtn,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_outline,
              color: AppColors.surfaceWhite,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${activity.title} saved as "${newStatus.label}".',
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSkip(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Skip ${activity.title}?'),
        content: const Text(
          'The module is saved as skipped. Data already recorded for it is kept. '
          'You can resume it while the assessment is in progress.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep Module'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Skip Module'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await _setStatus(context, ActivityStatus.skipped);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (activity.id != 'handwriting') return _page(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final content = controller.content;
        final status = controller.statusOf(activity.id);
        // Nothing to show yet, or skipped: the ordinary page explains that.
        if (content == null || status == ActivityStatus.skipped) {
          return _page(context);
        }
        final canEdit = controller.hasActiveAssessment && !controller.busy;
        return HandwritingPages(
          controller: controller,
          content: content,
          onSkip: canEdit ? () => _confirmSkip(context) : null,
          onComplete: canEdit && status != ActivityStatus.completed
              ? () => _setStatus(context, ActivityStatus.completed)
              : null,
        );
      },
    );
  }

  /// The headline of each page: plain words, then the highlighted ones.
  (String, String) get _headline => switch (activity.id) {
    'handwriting' => ('Copy and', 'write.'),
    'reading' => ('Read the passage', 'aloud.'),
    'phonological' => ('Listen and', 'answer.'),
    'ran' => ('Name the items', 'in order.'),
    _ => ('Repeat the', 'numbers.'),
  };

  Widget _page(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final status = controller.statusOf(activity.id);
        final canEdit = controller.hasActiveAssessment && !controller.busy;
        final content = controller.content;
        final skipped = status == ActivityStatus.skipped;
        final controls = controller.hasActiveAssessment && content != null;
        final (title, highlight) = _headline;

        return Scaffold(
          backgroundColor: AppColors.surfaceSoft,
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_rounded,
                color: AppColors.textHeading,
              ),
              tooltip: 'Return to Assessment Activities',
              onPressed: () => Navigator.of(context).pop(),
            ),
            titleSpacing: 0,
            title: Text(activity.shortTitle),
            actions: [
              if (controls && !skipped)
                TextButton(
                  onPressed: canEdit ? () => _confirmSkip(context) : null,
                  child: const Text('Skip Module'),
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const OfflineBanner(),
                            HighlightHeadline(title, highlight: highlight),
                            const SizedBox(height: 18),
                            if (content == null)
                              InkCard(
                                child: Text(
                                  '${activity.shortDescription}\n\n'
                                  'Start the assessment and choose an age group on the previous '
                                  'screen to see this module\'s questions.',
                                  style: const TextStyle(
                                    height: 1.45,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              )
                            else if (skipped)
                              const InkCard(
                                color: AppColors.peach,
                                child: Text(
                                  'This module was skipped. Resume it below to record data.',
                                  style: TextStyle(color: AppColors.streakSub),
                                ),
                              )
                            else
                              ModuleContent(
                                controller: controller,
                                activityKey: activity.id,
                                content: content,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (controls)
                  BottomDock(
                    child: skipped
                        ? ElevatedButton.icon(
                            onPressed: canEdit
                                ? () => _setStatus(
                                    context,
                                    ActivityStatus.inProgress,
                                  )
                                : null,
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Resume Module'),
                          )
                        : ElevatedButton.icon(
                            onPressed:
                                canEdit && status != ActivityStatus.completed
                                ? () => _setStatus(
                                    context,
                                    ActivityStatus.completed,
                                  )
                                : null,
                            icon: const Icon(Icons.check_rounded),
                            label: const Text('Mark Module Completed'),
                          ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
