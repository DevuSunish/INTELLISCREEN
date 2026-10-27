import 'package:flutter/material.dart';

/// Status of an individual module within an assessment session.
enum ActivityStatus {
  notStarted,
  inProgress,
  completed,
  skipped,
}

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
        return const Color(0xFF64748B);
      case ActivityStatus.inProgress:
        return const Color(0xFF0369A1);
      case ActivityStatus.completed:
        return const Color(0xFF0F766E);
      case ActivityStatus.skipped:
        return const Color(0xFFB45309);
    }
  }

  Color get bgColor {
    switch (this) {
      case ActivityStatus.notStarted:
        return const Color(0xFFF1F5F9);
      case ActivityStatus.inProgress:
        return const Color(0xFFE0F2FE);
      case ActivityStatus.completed:
        return const Color(0xFFCCFBF1);
      case ActivityStatus.skipped:
        return const Color(0xFFFEF3C7);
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
  bool get isFinished => this == ActivityStatus.completed || this == ActivityStatus.skipped;
}

/// One of the five Session 1 modules. The [id] is the stable activity key
/// shared with the backend; the module's questions come from the backend.
class AssessmentActivity {
  final String id;
  final String title;
  final String shortDescription;
  final IconData icon;
  final Color accentColor;

  const AssessmentActivity({
    required this.id,
    required this.title,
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
      shortDescription:
          'Copying and dictation on paper. The app times each task; the sheet is photographed separately.',
      icon: Icons.draw_outlined,
      accentColor: Color(0xFF0D9488),
    ),
    AssessmentActivity(
      id: 'reading',
      title: 'Reading',
      shortDescription: 'The child reads the passage aloud. Audio is recorded.',
      icon: Icons.menu_book_rounded,
      accentColor: Color(0xFF0284C7),
    ),
    AssessmentActivity(
      id: 'phonological',
      title: 'Phonological Awareness',
      shortDescription:
          'Each item is marked Correct, Incorrect or Not attempted, with optional remarks.',
      icon: Icons.record_voice_over_outlined,
      accentColor: Color(0xFF0F766E),
    ),
    AssessmentActivity(
      id: 'ran',
      title: 'Rapid Automatized Naming (RAN)',
      shortDescription: 'The child names the grid items left to right. Timed and audio recorded.',
      icon: Icons.timer_outlined,
      accentColor: Color(0xFFD97706),
    ),
    AssessmentActivity(
      id: 'memory',
      title: 'Memory (Digit Recall – Forward)',
      shortDescription: 'The child repeats digit sequences in the same order. Audio is recorded.',
      icon: Icons.psychology_outlined,
      accentColor: Color(0xFF6366F1),
    ),
  ];
}
