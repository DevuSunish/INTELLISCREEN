import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Status of an individual module within an assessment session.
enum ActivityStatus { notStarted, inProgress, completed, skipped }

/// Conversion to and from the backend's activity status vocabulary.
extension ActivityStatusApi on ActivityStatus {
  String get apiValue {
    switch (this) {
      case ActivityStatus.notStarted:
        return 'not_started';
      case ActivityStatus.inProgress:
        return 'in_progress';
      case ActivityStatus.completed:
        return 'completed';
      case ActivityStatus.skipped:
        return 'skipped';
    }
  }

  static ActivityStatus fromApi(String value) {
    for (final status in ActivityStatus.values) {
      if (status.apiValue == value) return status;
    }
    throw FormatException('Unknown activity status "$value"');
  }
}

extension ActivityStatusExtension on ActivityStatus {
  String get label {
    switch (this) {
      case ActivityStatus.notStarted:
        return 'Not Started';
      case ActivityStatus.inProgress:
        return 'In Progress';
      case ActivityStatus.completed:
        return 'Completed';
      case ActivityStatus.skipped:
        return 'Skipped';
    }
  }

  Color get textColor {
    switch (this) {
      case ActivityStatus.notStarted:
        return AppColors.textMuted;
      case ActivityStatus.inProgress:
        return AppColors.primaryBtn;
      case ActivityStatus.completed:
        return AppColors.primaryBtn;
      case ActivityStatus.skipped:
        return AppColors.streakSub;
    }
  }

  Color get bgColor {
    switch (this) {
      case ActivityStatus.notStarted:
        return AppColors.surfaceSoft;
      case ActivityStatus.inProgress:
        return AppColors.bgPage;
      case ActivityStatus.completed:
        return AppColors.surfaceSky;
      case ActivityStatus.skipped:
        return AppColors.peach;
    }
  }

  IconData get icon {
    switch (this) {
      case ActivityStatus.notStarted:
        return Icons.radio_button_unchecked_rounded;
      case ActivityStatus.inProgress:
        return Icons.pending_outlined;
      case ActivityStatus.completed:
        return Icons.check_circle_rounded;
      case ActivityStatus.skipped:
        return Icons.skip_next_rounded;
    }
  }

  /// Completed or skipped: the module no longer blocks completing the assessment.
  bool get isFinished =>
      this == ActivityStatus.completed || this == ActivityStatus.skipped;
}

/// One of the five Session 1 modules. The [id] is the stable activity key
/// shared with the backend; the module's questions come from the backend.
class AssessmentActivity {
  final String id;
  final String title;

  /// For narrow places such as the app bar.
  final String shortTitle;
  final String shortDescription;
  final IconData icon;
  final Color accentColor;

  const AssessmentActivity({
    required this.id,
    required this.title,
    required this.shortTitle,
    required this.shortDescription,
    required this.icon,
    required this.accentColor,
  });
}

/// Catalog of the five modules, in workflow order.
class ScreeningActivities {
  static const List<AssessmentActivity> all = [
    AssessmentActivity(
      id: 'handwriting',
      title: 'Handwriting',
      shortTitle: 'Handwriting',
      shortDescription: 'The child completes a copying task and a dictation task on paper. Each task is timed and then photographed.',
      icon: Icons.draw_outlined,
      accentColor: AppColors.primaryBtn,
    ),
    AssessmentActivity(
      id: 'reading',
      title: 'Reading',
      shortTitle: 'Reading',
      shortDescription:
          'The child reads a short passage aloud. An audio recording is made.',
      icon: Icons.menu_book_rounded,
      accentColor: AppColors.primaryBtn,
    ),
    AssessmentActivity(
      id: 'phonological',
      title: 'Phonological Awareness',
      shortTitle: 'Phonological',
      shortDescription: 'The child answers questions about the sounds in words. Each response is marked, with optional remarks.',
      icon: Icons.record_voice_over_outlined,
      accentColor: AppColors.primaryBtn,
    ),
    AssessmentActivity(
      id: 'ran',
      title: 'Rapid Automatized Naming (RAN)',
      shortTitle: 'Rapid Naming',
      shortDescription: 'The child names a series of items from left to right. The task is timed and an audio recording is made.',
      icon: Icons.timer_outlined,
      accentColor: AppColors.streakSub,
    ),
    AssessmentActivity(
      id: 'memory',
      title: 'Memory (Digit Recall – Forward)',
      shortTitle: 'Memory',
      shortDescription: 'The child repeats sequences of numbers in the same order. The numbers they say are typed in.',
      icon: Icons.psychology_outlined,
      accentColor: AppColors.navy,
    ),
  ];
}
