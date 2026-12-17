import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../models/child_record.dart';
import '../services/api_client.dart';
import '../state/assessment_controller.dart';
import 'activity_detail_screen.dart';
import 'module_intro_screen.dart';
import 'children_screen.dart' show LoadErrorCard;
import 'offline_banner.dart';

/// Screen managing the multi-activity assessment workflow for a specific child.
/// Coordinates session status across five screening activities:
/// Handwriting, Reading, Phonological Awareness, RAN, and Memory.
/// The assessment and every activity status are saved to the backend.
class AssessmentWorkflowScreen extends StatefulWidget {
  final ChildRecord child;

  const AssessmentWorkflowScreen({super.key, required this.child});

  @override
  State<AssessmentWorkflowScreen> createState() =>
      _AssessmentWorkflowScreenState();
}

class _AssessmentWorkflowScreenState extends State<AssessmentWorkflowScreen> {
  late final AssessmentController _controller = AssessmentController(
    child: widget.child,
  );

  ChildRecord get child => widget.child;

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError ? AppColors.danger : AppColors.primaryBtn,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        content: Text(
          message,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
      ),
    );
  }

  /// Asks the assessor for the age group, then starts Session 1 for it.
  Future<void> _startAssessment() async {
    // The child's age picks the questions. Ask only when it cannot.
    var ageGroup = ageGroupForAge(child.age);
    ageGroup ??= await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Choose the age group'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'Session 1 questions for this age group will be used.',
              style: TextStyle(fontSize: 14, color: AppColors.textMuted),
            ),
          ),
          for (final group in assessmentAgeGroups)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(group),
              child: Text(
                ageGroupLabel(group),
                style: const TextStyle(fontSize: 15),
              ),
            ),
        ],
      ),
    );
    if (ageGroup == null) return;

    try {
      await _controller.start(ageGroup);
      _showMessage(
        'Assessment started for ${child.name}. Progress is saved as you go.',
      );
    } on ApiException catch (error) {
      _showMessage('Could not start the assessment: $error', isError: true);
    }
  }

  /// A module still to be done opens with its title and rules; a finished or
  /// unstarted one goes straight to its page.
  void _openModule(AssessmentActivity activity) {
    Widget questions(BuildContext context) =>
        ActivityDetailScreen(controller: _controller, activity: activity);
    final content = _controller.content;
    final status = _controller.statusOf(activity.id);
    final intro =
        content != null &&
        _controller.hasActiveAssessment &&
        (status == ActivityStatus.notStarted ||
            status == ActivityStatus.inProgress);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: intro
            ? (_) => ModuleIntroScreen(
                activity: activity,
                content: content,
                questions: questions,
              )
            : questions,
      ),
    );
  }

  /// Marks the saved assessment completed; the backend checks every activity is done.
  Future<void> _completeSession() async {
    try {
      await _controller.complete();
    } on ApiException catch (error) {
      _showMessage('Could not complete the assessment: $error', isError: true);
      return;
    }

    try {
      await childrenStore.refreshProgress(child);
    } on ApiException {
      // The profile screen reloads progress and shows any error itself.
    }

    _showMessage('Assessment completed and saved for ${child.name}.');
    if (mounted) Navigator.of(context).pop();
  }

  /// Cancels the in-progress assessment after confirmation.
  Future<void> _cancelAssessment() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this assessment?'),
        content: const Text(
          'The assessment stays in the history as cancelled and its activities can no longer be changed. '
          'You can start a new assessment afterwards.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep Assessment'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel Assessment'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _controller.cancel();
      _showMessage('Assessment cancelled for ${child.name}.');
    } on ApiException catch (error) {
      _showMessage('Could not cancel the assessment: $error', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryTeal = AppColors.primaryBtn;

    return Scaffold(
      backgroundColor: AppColors.surfaceSoft,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: AppColors.textHeading,
          ),
          tooltip: 'Return to Child Profile',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Assessment Workflow',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textHeading,
          ),
        ),
        actions: [
          ListenableBuilder(
            listenable: _controller,
            builder: (context, _) => IconButton(
              tooltip: 'Cancel Assessment',
              icon: const Icon(
                Icons.cancel_outlined,
                color: AppColors.textMuted,
              ),
              onPressed: _controller.hasActiveAssessment && !_controller.busy
                  ? _cancelAssessment
                  : null,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) {
                  final activities = _controller.activities;
                  final int finishedCount = _controller.finishedCount;
                  final double progressPercent = activities.isEmpty
                      ? 0.0
                      : finishedCount / activities.length;
                  final String? ageGroup = _controller.assessment?.ageGroup;
                  final bool active = _controller.hasActiveAssessment;
                  final bool busy = _controller.busy;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const OfflineBanner(),
                      // 1. Child Details Header Card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(24),

                          boxShadow: const [
                            BoxShadow(
                              color: AppColors.shadow,
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 50,
                              height: 50,
                              decoration: const BoxDecoration(
                                color: AppColors.surfaceSky,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.child_care_rounded,
                                color: primaryTeal,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          child.name,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textHeading,
                                          ),
                                        ),
                                      ),
                                      if (child.isDemoRecord)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.surfaceSoft,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: const Text(
                                            'DEMO',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${child.grade} • ${child.ageLabel} • ID: ${child.participantCode}',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Session Progress Overview Card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              AppColors.primaryBtn,
                              AppColors.primaryBtn,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Assessment Session Status',
                                    style: TextStyle(
                                      color: AppColors.surfaceWhite,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),

                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceWhite.withValues(
                                      alpha: 0.2,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    _controller.statusLabel,
                                    style: const TextStyle(
                                      color: AppColors.surfaceWhite,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: progressPercent,
                                minHeight: 8,
                                backgroundColor: AppColors.surfaceWhite
                                    .withValues(alpha: 0.25),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  AppColors.surfaceWhite,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              [
                                if (active && ageGroup != null)
                                  'Session 1 • ${ageGroupLabel(ageGroup)}',
                                '$finishedCount of ${activities.length} modules completed or skipped',
                              ].join('  •  '),
                              style: TextStyle(
                                color: AppColors.surfaceWhite.withValues(
                                  alpha: 0.95,
                                ),
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      if (_controller.loading)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: LinearProgressIndicator(),
                        )
                      else if (_controller.loadError != null) ...[
                        LoadErrorCard(
                          title: 'Could not load saved assessment progress',
                          message: _controller.loadError!,
                          onRetry: _controller.load,
                        ),
                        const SizedBox(height: 16),
                      ] else if (!active) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceWhite,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: const [
                              BoxShadow(
                                color: AppColors.shadow,
                                blurRadius: 24,
                                offset: Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'No assessment in progress',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textHeading,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                ageGroupForAge(child.age) == null
                                    ? 'Start an assessment and choose the age group to see the Session 1 questions and record responses.'
                                    : 'Session 1 questions for ${ageGroupLabel(ageGroupForAge(child.age)!).toLowerCase()} will be shown, based on the child\'s age (${child.age}).',
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.4,
                                  color: AppColors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryTeal,
                                  foregroundColor: AppColors.surfaceWhite,
                                  minimumSize: const Size.fromHeight(46),
                                ),
                                onPressed: busy ? null : _startAssessment,
                                icon: busy
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AppColors.surfaceWhite,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.play_arrow_rounded,
                                        size: 20,
                                      ),
                                label: const Text('Start Assessment'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Section Header
                      Row(
                        children: [
                          const Text(
                            'Screening Activities',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textHeading,
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'Tap a module to open it',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // 2. The Five Assessment Activity Cards
                      ...activities.map(
                        (activity) => _ActivityCardItem(
                          activity: activity,
                          status: _controller.statusOf(activity.id),
                          onTap: () => _openModule(activity),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Complete Session Button
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryTeal,
                          foregroundColor: AppColors.surfaceWhite,
                          minimumSize: const Size.fromHeight(50),
                        ),
                        onPressed:
                            active && _controller.allActivitiesFinished && !busy
                            ? _completeSession
                            : null,
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 20,
                        ),
                        label: const Text(
                          'Complete & Save Screening Session',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (active && !_controller.allActivitiesFinished) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'Complete or skip all five modules to finish the assessment.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),

                      // Return to Profile button
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textMuted,
                          side: const BorderSide(color: AppColors.border),
                          minimumSize: const Size.fromHeight(46),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Return to Child Profile'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card representing an individual screening activity in the session.
class _ActivityCardItem extends StatelessWidget {
  final AssessmentActivity activity;
  final ActivityStatus status;
  final VoidCallback onTap;

  const _ActivityCardItem({
    required this.activity,
    required this.status,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surfaceWhite,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Activity icon in colored container
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: activity.accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  activity.icon,
                  color: activity.accentColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),

              // Title, description, and status pill
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            activity.title,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textHeading,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Status Pill
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: status.bgColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                status.icon,
                                size: 11,
                                color: status.textColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                status.label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: status.textColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      activity.shortDescription,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: AppColors.textMuted,
                      ),
                    ),
                    if (status == ActivityStatus.notStarted ||
                        status == ActivityStatus.inProgress) ...[
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: onTap,
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: const Text('Start'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),

              // Trailing arrow icon
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textHint,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
