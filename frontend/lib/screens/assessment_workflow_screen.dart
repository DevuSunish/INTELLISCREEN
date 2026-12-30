import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/celebration.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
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

  /// The session picked on this page, if it was changed.
  String? _chosenSession;

  String get _session =>
      _chosenSession ??
      childrenStore
          .progressFor(child)
          ?.nextSession(ageGroupForAge(child.age)) ??
      'S01';

  /// Starts the chosen session, asking for the age group if the age is unknown.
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
              'The questions for this age group will be used.',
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
      await _controller.start(ageGroup, session: _session);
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
    // A finished module is not done twice in one assessment.
    if (_controller.hasActiveAssessment &&
        _controller.statusOf(activity.id) == ActivityStatus.completed) {
      _showMessage(
        '${activity.title} is finished and cannot be repeated in this '
        'assessment. A new assessment has it again.',
      );
      return;
    }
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
    Widget questions(BuildContext context) => ActivityDetailScreen(
      controller: _controller,
      activity: activity,
      onNext: (next) {
        if (mounted) _openModule(next);
      },
    );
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

    if (!mounted) return;
    final navigator = Navigator.of(context);
    final saved = 'Assessment completed and saved for ${child.name}.';
    // Nothing to celebrate when every module was skipped.
    if (_controller.activities.any(
      (a) => _controller.statusOf(a.id) == ActivityStatus.completed,
    )) {
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => BigCelebrationScreen(saved: saved),
        ),
      );
    } else {
      _showMessage(saved);
    }
    if (mounted) navigator.pop();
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

  /// The first activity still to be done, if any.
  AssessmentActivity? get _next {
    for (final activity in _controller.activities) {
      if (!_controller.statusOf(activity.id).isFinished) return activity;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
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
        titleSpacing: 0,
        title: const Wordmark(
          fontSize: 20,
          color: AppColors.navy,
          rays: AppColors.mascot,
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
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: _content(),
                    ),
                  ),
                ),
              ),
              _dock(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content() {
    final activities = _controller.activities;
    final active = _controller.hasActiveAssessment;
    final ageGroup = _controller.assessment?.ageGroup;
    final next = _next;
    final (title, highlight) = !active
        ? ('Five activities,', 'one session.')
        : next == null
        ? ('All activities', 'are done.')
        : _controller.finishedCount == 0
        ? ("Let's start with", '${next.shortTitle}.')
        : ('Next activity:', '${next.shortTitle}.');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OfflineBanner(),
        HighlightHeadline(title, highlight: highlight),
        const SizedBox(height: 12),
        Text(
          '${child.name} • ${child.grade} • ${child.ageLabel}\n'
          'ID: ${child.participantCode}',
          style: const TextStyle(
            fontSize: 14,
            height: 1.45,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            InkChip(_controller.statusLabel),
            if (active && ageGroup != null)
              InkChip(
                '${sessionLabel(_controller.assessment?.session)} • '
                '${ageGroupLabel(ageGroup)}',
              ),
            if (child.isDemoRecord) const InkChip('DEMO'),
          ],
        ),
        const SizedBox(height: 14),
        if (_controller.loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: LinearProgressIndicator(),
          )
        else if (_controller.loadError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: LoadErrorCard(
              title: 'Could not load saved assessment progress',
              message: _controller.loadError!,
              onRetry: _controller.load,
            ),
          )
        else
          _sparkCard(active, next),
        const SizedBox(height: 22),
        const Text(
          'Screening Activities',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const Text(
          'Tap a module to open it',
          style: TextStyle(color: AppColors.textMuted),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < activities.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + 2 && j < activities.length; j++) ...[
                    if (j > i) const SizedBox(width: 14),
                    Expanded(
                      child: _ActivityTile(
                        activity: activities[j],
                        status: _controller.statusOf(activities[j].id),
                        onTap: () => _openModule(activities[j]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (active && !_controller.allActivitiesFinished)
          const Text(
            'Complete or skip all five modules to finish the assessment.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Return to Child Profile'),
        ),
      ],
    );
  }

  /// What to do now, with the mascot peeking over the card.
  Widget _sparkCard(bool active, AssessmentActivity? next) {
    final startAge = ageGroupForAge(child.age);
    final (badge, heading, text) = !active
        ? (
            'New assessment',
            'Choose the session',
            startAge == null
                ? 'Session 2 has different questions from Session 1. The age group is chosen next.'
                : 'Session 2 has different questions from Session 1. Both are for ${ageGroupLabel(startAge).toLowerCase()}, based on the child\'s age (${child.age}).',
          )
        : next == null
        ? (
            'Finished',
            'Save the session',
            'Every activity is completed or skipped. Save the session to finish the assessment.',
          )
        : (
            'Next up',
            'Activity ${_controller.activities.indexOf(next) + 1} of ${_controller.activities.length}',
            next.shortDescription,
          );
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 18),
            child: Mascot(
              size: 104,
              mood: next == null ? MascotMood.excited : MascotMood.happy,
              acts: [
                next == null ? MascotAct.wave : MascotAct.ofModule(next.id),
              ],
            ),
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: InkCard(
            color: AppColors.spark,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkChip(badge),
                const SizedBox(height: 10),
                Text(
                  heading,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  text,
                  style: const TextStyle(height: 1.45, color: AppColors.navy),
                ),
                if (!active) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final session in assessmentSessions)
                        ChoiceChip(
                          label: Text(sessionLabel(session)),
                          selected: _session == session,
                          selectedColor: AppColors.lavender,
                          onSelected: (_) =>
                              setState(() => _chosenSession = session),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Progress and the one main action, always in reach.
  Widget _dock() {
    final active = _controller.hasActiveAssessment;
    final busy = _controller.busy || _controller.loading;
    final next = _next;
    final (label, action) = !active
        ? ('Start Assessment', _startAssessment)
        : next == null
        ? ('Complete & Save Screening Session', _completeSession)
        : (
            _controller.statusOf(next.id) == ActivityStatus.inProgress
                ? 'Continue activity'
                : 'Start activity',
            () => _openModule(next),
          );
    final ready = !busy && _controller.loadError == null;
    return BottomDock(
      header: _ProgressChecks(
        done: [
          for (final activity in _controller.activities)
            _controller.statusOf(activity.id).isFinished,
        ],
      ),
      child: ElevatedButton.icon(
        onPressed: ready ? action : null,
        iconAlignment: IconAlignment.end,
        icon: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.arrow_forward_rounded, size: 20),
        label: Text(label),
      ),
    );
  }
}

/// One box per activity, ticked when it is completed or skipped.
class _ProgressChecks extends StatelessWidget {
  const _ProgressChecks({required this.done});

  final List<bool> done;

  @override
  Widget build(BuildContext context) {
    final count = done.where((d) => d).length;
    return Semantics(
      label: '$count of ${done.length} modules finished',
      excludeSemantics: true,
      child: Row(
        children: [
          for (final ticked in done)
            Container(
              width: 24,
              height: 24,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: ticked ? AppColors.olive : AppColors.surfaceWhite,
                borderRadius: BorderRadius.circular(7),
                border: AppShapes.inkBorder,
              ),
              child: ticked
                  ? const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: AppColors.navy,
                    )
                  : null,
            ),
          Expanded(
            child: Text(
              '$count of ${done.length} modules',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// One activity in the two-column grid.
class _ActivityTile extends StatelessWidget {
  final AssessmentActivity activity;
  final ActivityStatus status;
  final VoidCallback onTap;

  const _ActivityTile({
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
    _ => AppColors.cream,
  };

  @override
  Widget build(BuildContext context) {
    final action = switch (status) {
      ActivityStatus.notStarted => 'Start',
      ActivityStatus.inProgress => 'Continue',
      _ => 'View',
    };
    return InkCard(
      color: _tint,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(activity.icon, size: 30, color: AppColors.navy),
          const SizedBox(height: 10),
          Text(
            activity.title,
            style: const TextStyle(
              fontSize: 15,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          const Spacer(),
          const SizedBox(height: 12),
          InkChip(status.label, icon: status.icon),
          const SizedBox(height: 8),
          Row(
            children: [
              Flexible(
                child: Text(
                  action,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: AppColors.navy,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
