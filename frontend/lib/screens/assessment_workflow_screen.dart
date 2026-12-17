import 'dart:async';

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
  Future<void> _startAssessment({bool announce = true}) async {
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
      // Not when a module is opening: the message would cover its buttons.
      if (!announce) return;
      _showMessage(
        'Assessment started for ${child.name}. Progress is saved as you go.',
      );
    } on ApiException catch (error) {
      _showMessage('Could not start the assessment: $error', isError: true);
    }
  }

  /// A module still to be done opens with its title and rules; a finished or
  /// unstarted one goes straight to its page.
  bool _opening = false;

  /// Returns once nothing is being loaded or saved.
  Future<void> _settled() {
    if (!_controller.loading && !_controller.busy) return Future.value();
    final done = Completer<void>();
    void check() {
      if (_controller.loading || _controller.busy) return;
      _controller.removeListener(check);
      done.complete();
    }

    _controller.addListener(check);
    return done.future;
  }

  Future<void> _openModule(AssessmentActivity activity) async {
    if (_opening) return;
    _opening = true;
    try {
      // Stay here until the questions have arrived, so nothing shows between
      // this screen and the module.
      await _settled();
      if (!mounted || _controller.loadError != null) return;
      // Starting a module starts the assessment too.
      if (!_controller.hasActiveAssessment) {
        await _startAssessment(announce: false);
        if (!mounted || !_controller.hasActiveAssessment) return;
      }
      if (_controller.content == null) {
        _showMessage(
          'Could not load the questions. Check the connection and try again.',
          isError: true,
        );
        unawaited(_controller.load());
        return;
      }
      _showModule(activity);
    } finally {
      _opening = false;
    }
  }

  void _showModule(AssessmentActivity activity) {
    Widget questions(BuildContext context) =>
        ActivityDetailScreen(controller: _controller, activity: activity);
    final content = _controller.content;
    final status = _controller.statusOf(activity.id);
    // Handwriting opens straight at its first step.
    final intro =
        activity.id != 'handwriting' &&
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
                      _SessionHeader(
                        child: child,
                        statusLabel: _controller.statusLabel,
                        sessionLabel: active && ageGroup != null
                            ? 'Session 1 • ${ageGroupLabel(ageGroup)}'
                            : null,
                        finished: finishedCount,
                        total: activities.length,
                        progress: progressPercent,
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
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: AppColors.peach,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'No assessment in progress',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                ageGroupForAge(child.age) == null
                                    ? 'Start an assessment and choose the age group to see the Session 1 questions and record responses.'
                                    : 'Session 1 questions for ${ageGroupLabel(ageGroupForAge(child.age)!).toLowerCase()} will be shown, based on the child\'s age (${child.age}).',
                                style: const TextStyle(
                                  fontSize: 15,
                                  height: 1.5,
                                  color: AppColors.navy,
                                ),
                              ),
                              const SizedBox(height: 14),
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
                      const Text(
                        'Screening Activities',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textHeading,
                        ),
                      ),
                      const Text(
                        'Tap a module to open it',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 14),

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

/// The child being assessed and how much of the session is done.
class _SessionHeader extends StatelessWidget {
  final ChildRecord child;
  final String statusLabel;
  final String? sessionLabel;
  final int finished;
  final int total;
  final double progress;

  const _SessionHeader({
    required this.child,
    required this.statusLabel,
    required this.sessionLabel,
    required this.finished,
    required this.total,
    required this.progress,
  });

  Widget _chip(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(
      color: AppColors.surfaceWhite,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AppColors.navy,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceSky,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textOnSky,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${child.grade} • ${child.ageLabel}\nID: ${child.participantCode}',
                      style: const TextStyle(
                        height: 1.5,
                        color: AppColors.textOnSky,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 76,
                height: 76,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 8,
                      strokeCap: StrokeCap.round,
                      backgroundColor: AppColors.surfaceWhite,
                      color: AppColors.primaryBtn,
                    ),
                    Center(
                      child: Text(
                        '$finished/$total',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(statusLabel),
              if (sessionLabel != null) _chip(sessionLabel!),
              if (child.isDemoRecord) _chip('DEMO'),
            ],
          ),
        ],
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

  /// Each module keeps its own pastel so it is easy to find again.
  Color get _tint => switch (activity.id) {
    'handwriting' => AppColors.peach,
    'reading' => AppColors.pink,
    'phonological' => AppColors.lavender,
    'ran' => AppColors.surfaceSky,
    _ => AppColors.bgPage,
  };

  @override
  Widget build(BuildContext context) {
    final action = switch (status) {
      ActivityStatus.notStarted => 'Start',
      ActivityStatus.inProgress => 'Continue',
      _ => 'View',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: _tint,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: AppColors.surfaceWhite,
                      child: Icon(activity.icon, color: AppColors.navy),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        activity.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  activity.shortDescription,
                  style: const TextStyle(height: 1.5, color: AppColors.navy),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(status.icon, size: 16, color: AppColors.navy),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        status.label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: AppColors.surfaceWhite,
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: onTap,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      label: Text(action),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
