import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'sharing_card.dart';
import '../models/child_record.dart';
import '../models/json_utils.dart';
import '../services/api_client.dart';
import 'assessment_record_screen.dart';
import 'assessment_workflow_screen.dart';
import 'children_screen.dart' show LoadErrorCard;
import 'privacy_policy_screen.dart';

/// Screen displaying an individual child's details, screening history, and entry points.
/// History comes from the backend; no diagnostic claims are fabricated.
class ChildProfileScreen extends StatefulWidget {
  final ChildRecord child;

  const ChildProfileScreen({super.key, required this.child});

  @override
  State<ChildProfileScreen> createState() => _ChildProfileScreenState();
}

class _ChildProfileScreenState extends State<ChildProfileScreen> {
  late ChildRecord child = widget.child;
  bool _savingConsent = false;

  ChildProgress? _progress;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _progress = childrenStore.progressFor(child);
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final progress = await childrenStore.refreshProgress(child);
      if (mounted) setState(() => _progress = progress);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// For a name that is missing (for example on a new phone) or wrong.
  Future<void> _editName() async {
    var name = child.hasName ? child.name : '';
    final entered = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Child's name"),
        content: TextFormField(
          initialValue: name,
          autofocus: true,
          maxLength: 50,

          onChanged: (value) => name = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(name),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (entered == null || entered.trim().isEmpty) return;
    final updated = await childrenStore.rename(child, entered);
    if (mounted) setState(() => child = updated);
  }

  /// Adds a missing date of birth, with the same limits as a new profile.
  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      helpText: 'Date of birth',
      initialDate: DateTime(now.year - 8, now.month, 1),
      firstDate: DateTime(now.year - 16, now.month, now.day + 1),
      lastDate: DateTime(now.year - 5, now.month, now.day),
    );
    if (picked == null) return;
    final updated = await childrenStore.setBirthDate(child, picked);
    if (mounted) setState(() => child = updated);
  }

  Future<void> _setConsent({bool? audio, bool? photo, bool? transcript}) async {
    if (_savingConsent) return;
    setState(() => _savingConsent = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = await childrenStore.setConsent(
        child,
        audio: audio,
        photo: photo,
        transcript: transcript,
      );
      if (mounted) setState(() => child = updated);
    } on ApiException catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not save consent: ${error.message}')),
      );
    } finally {
      if (mounted) setState(() => _savingConsent = false);
    }
  }

  bool get _allConsented =>
      child.audioConsentAt != null &&
      child.photoConsentAt != null &&
      child.transcriptConsentAt != null;

  Widget _consentSwitch({
    required String title,
    required String missing,
    required DateTime? givenAt,
    required ValueChanged<bool> onChanged,
  }) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    value: givenAt != null,
    onChanged: _savingConsent ? null : onChanged,
    title: Text(
      title,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
    subtitle: Text(
      givenAt == null
          ? 'Not given yet: $missing'
          : 'Consent given on ${formatDate(givenAt)}.',
      style: const TextStyle(fontSize: 12.5),
    ),
  );

  /// Consent and withdrawal, shown for real (non-demo) profiles only.
  Widget _privacyCard() {
    return Card(
      color: AppColors.pink,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Privacy and consent',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textHeading,
              ),
            ),
            _consentSwitch(
              title: 'Parent/guardian consented to audio recording',
              missing: 'voice tasks cannot be recorded for this child.',
              givenAt: child.audioConsentAt,
              onChanged: (given) => _setConsent(audio: given),
            ),
            _consentSwitch(
              title:
                  'Parent/guardian consented to photographs of the handwriting',
              missing: 'handwriting tasks are completed without photos.',
              givenAt: child.photoConsentAt,
              onChanged: (given) => _setConsent(photo: given),
            ),
            _consentSwitch(
              title: 'Parent/guardian consented to speech to text',
              missing: 'the reading is not turned into words.',
              givenAt: child.transcriptConsentAt,
              onChanged: (given) => _setConsent(transcript: given),
            ),
            const Text(
              'Speech to text sends the reading recording to Deepgram, a company '
              'in the United States, which returns the words.',
              style: TextStyle(fontSize: 12.5),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PrivacyPolicyScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.privacy_tip_outlined, size: 16),
                  label: const Text('Privacy policy'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Opens the assessment workflow, then reloads saved progress.
  Future<void> _navigateToAssessmentWorkflow(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AssessmentWorkflowScreen(child: child),
      ),
    );
    if (mounted) await _loadProgress();
  }

  /// Displays an informational dialog explaining longitudinal progress tracking requirements.
  void _showProgressTrackingPreview(BuildContext context) {
    final progress = _progress;
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.bgPage,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.timeline_rounded,
                  color: AppColors.primaryBtn,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Progress Tracking',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Longitudinal Trend for ${child.name}',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Longitudinal monitoring evaluates how a child responds to targeted instructional interventions over time.\n\n'
                'To plot progress curves, at least two completed screening sessions (e.g., Beginning of Year vs. Mid-Year) are required.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                progress == null
                    ? 'Saved progress could not be loaded.'
                    : 'Saved sessions: ${progress.totalAssessments} • '
                          'Completed: ${progress.completedAssessments} • '
                          'In progress: ${progress.inProgressAssessments} • '
                          'Screening results: ${progress.resultsAvailable}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textHeading,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  /// Once all consents are given, the card becomes this: what was agreed, the policy
  /// and a way to withdraw.
  Future<void> _showConsent() async {
    final withdraw = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Privacy and consent'),
        content: Text(
          'Parent/guardian consented to audio recording on '
          '${formatDate(child.audioConsentAt!)}, to photographs of the '
          'handwriting on ${formatDate(child.photoConsentAt!)} and to speech '
          'to text by Deepgram on ${formatDate(child.transcriptConsentAt!)}.\n\n'
          'After withdrawal nothing new is recorded, photographed or turned '
          'into words. A saved '
          'handwriting photo can be deleted where it is shown.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
            ),
            child: const Text('Privacy policy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('audio'),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Withdraw audio consent'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('photo'),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Withdraw photo consent'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('transcript'),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Withdraw speech to text consent'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (withdraw == null || !mounted) return;
    await switch (withdraw) {
      'audio' => _setConsent(audio: false),
      'photo' => _setConsent(photo: false),
      _ => _setConsent(transcript: false),
    };
  }

  /// Who the child is, on one sky card with white detail pills.
  Widget _header(String dobText, String registeredText) {
    return InkCard(
      padding: const EdgeInsets.all(20),
      color: AppColors.surfaceSky,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: Mascot(size: 100, mood: MascotMood.excited)),
          const SizedBox(height: 12),
          Text(
            child.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.textOnSky,
            ),
          ),
          if (child.hasName)
            Text(
              'Child code: ${child.participantCode}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textOnSky),
            ),
          Text(
            '${child.grade} • ${child.ageLabel} • ${child.gender}'
            '${child.isDemoRecord ? ' • DEMO' : ''}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textOnSky),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: child.dateOfBirth == null && !child.isDemoRecord
                    ? GestureDetector(
                        onTap: _pickBirthDate,
                        child: const _DetailPill(
                          label: 'Date of Birth',
                          value: 'Tap to add',
                          icon: Icons.edit_calendar_outlined,
                        ),
                      )
                    : _DetailPill(
                        label: 'Date of Birth',
                        value: dobText,
                        icon: Icons.cake_outlined,
                      ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _DetailPill(
                  label: 'Registered',
                  value: registeredText,
                  icon: Icons.calendar_today_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _DetailPill(
            label: 'Status',
            value: _progress?.statusSummary ?? 'Status unavailable',
            icon: Icons.verified_outlined,
          ),
          if (child.notes != null && child.notes!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Demo Profile Notes (illustrative, not saved data):\n${child.notes}',
              style: const TextStyle(fontSize: 13, color: AppColors.textOnSky),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryTeal = AppColors.primaryBtn;

    // Format DOB string
    final String dobText = child.dateOfBirth != null
        ? '${child.dateOfBirth!.month}/${child.dateOfBirth!.day}/${child.dateOfBirth!.year}'
        : 'Not recorded';

    // Format registration date string
    final String registeredText = child.registeredDate != null
        ? formatDate(child.registeredDate!)
        : 'Not recorded';

    return Scaffold(
      backgroundColor: AppColors.surfaceSoft,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: AppColors.textHeading,
          ),
          tooltip: 'Return to Children',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          child.name,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textHeading,
          ),
        ),
        actions: [
          if (!child.isDemoRecord && child.isOwner && _allConsented)
            IconButton(
              tooltip: 'Privacy and consent',
              icon: const Icon(Icons.verified_user_outlined),
              onPressed: _showConsent,
            ),
          if (!child.isDemoRecord)
            IconButton(
              tooltip: "Edit child's name",
              icon: const Icon(Icons.edit_outlined),
              onPressed: _editName,
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(dobText, registeredText),
                  if (!child.isDemoRecord && child.isOwner) ...[
                    const SizedBox(height: 14),
                    SharingCard(child: child),
                    if (!_allConsented) ...[
                      const SizedBox(height: 14),
                      _privacyCard(),
                    ],
                  ],
                  const SizedBox(height: 20),

                  // Actions / Quick Entry Points
                  const Text(
                    'Screening Actions',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textHeading,
                    ),
                  ),
                  const SizedBox(height: 10),

                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Entry Point 1: New Assessment
                      SizedBox(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryTeal,
                            foregroundColor: AppColors.surfaceWhite,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () =>
                              _navigateToAssessmentWorkflow(context),
                          icon: const Icon(Icons.add_task_rounded, size: 18),
                          label: const Text(
                            'New Assessment',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Entry Point 2: Progress Tracking
                      SizedBox(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryBtn,
                            side: AppShapes.ink,
                            backgroundColor: AppColors.bgPage,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () =>
                              _showProgressTrackingPreview(context),
                          icon: const Icon(Icons.timeline_rounded, size: 18),
                          label: const Text(
                            'Progress Tracking',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Assessment History Section with Reactive Empty / Non-Empty States
                  const Text(
                    'Assessment History',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textHeading,
                    ),
                  ),
                  const SizedBox(height: 10),

                  Builder(
                    builder: (context) {
                      final progress = _progress;

                      if (progress == null && _loading) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }

                      if (progress == null) {
                        return LoadErrorCard(
                          title: 'Could not load assessment history',
                          message: _error ?? 'Unknown error',
                          onRetry: _loadProgress,
                        );
                      }

                      final assessments = progress.history;

                      // EMPTY STATE: If the child has no saved assessments
                      if (assessments.isEmpty) {
                        return Card(
                          color: AppColors.peach,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 32,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Mascot(size: 110, mood: MascotMood.calm),
                                const SizedBox(height: 16),

                                // Required heading
                                const Text(
                                  'No assessments yet',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textHeading,
                                  ),
                                ),
                                const SizedBox(height: 8),

                                // Short explanation
                                Text(
                                  'Completed screening sessions, observation notes, and indicators for ${child.name} will appear here.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    height: 1.5,
                                    color: AppColors.navy,
                                  ),
                                ),
                                const SizedBox(height: 20),

                                // Required "Start New Assessment" button
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryTeal,
                                    foregroundColor: AppColors.surfaceWhite,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 12,
                                    ),
                                  ),
                                  onPressed: () =>
                                      _navigateToAssessmentWorkflow(context),
                                  icon: const Icon(
                                    Icons.add_task_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Start New Assessment'),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      // NON-EMPTY STATE: Display saved records for this child
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceSky,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${assessments.length} Saved Record${assessments.length > 1 ? 's' : ''}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryBtn,
                                  ),
                                ),
                              ),

                              TextButton.icon(
                                onPressed: () =>
                                    _navigateToAssessmentWorkflow(context),
                                icon: const Icon(
                                  Icons.add_task_rounded,
                                  size: 16,
                                  color: primaryTeal,
                                ),
                                label: const Text(
                                  'Start New Assessment',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: primaryTeal,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ...assessments.map(
                            (record) => _AssessmentCardItem(record: record),
                          ),
                        ],
                      );
                    },
                  ),
                  if (_progress != null && _error != null) ...[
                    const SizedBox(height: 10),
                    LoadErrorCard(
                      title: 'Could not refresh assessment history',
                      message: _error!,
                      onRetry: _loadProgress,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Explains why a saved assessment has no screening result.
String _noResultText(AssessmentSummary record) {
  if (record.status != AssessmentStatus.completed) {
    return 'No result. Screening is only available for completed assessments.';
  }
  switch (record.inferenceStatus) {
    case InferenceStatus.pending:
      return 'Screening model run in progress. No result yet.';
    case InferenceStatus.failed:
      return 'The screening model run failed, so no result was saved. It can be retried.';
    case InferenceStatus.completed:
    case null:
      return 'No screening result has been generated. Completing activities does not produce a result; '
          'the screening model is run separately and is not connected yet.';
  }
}

/// Card displaying a saved assessment of a child, as returned by the backend.
class _AssessmentCardItem extends StatelessWidget {
  final AssessmentSummary record;

  const _AssessmentCardItem({required this.record});

  @override
  Widget build(BuildContext context) {
    Color statusBgColor;
    Color statusTextColor;
    IconData statusIcon;

    switch (record.status) {
      case AssessmentStatus.completed:
        statusBgColor = AppColors.surfaceSky;
        statusTextColor = AppColors.primaryBtn;
        statusIcon = Icons.check_circle_outline_rounded;
      case AssessmentStatus.inProgress:
        statusBgColor = AppColors.bgPage;
        statusTextColor = AppColors.primaryBtn;
        statusIcon = Icons.pending_outlined;
      case AssessmentStatus.cancelled:
        statusBgColor = AppColors.surfaceSoft;
        statusTextColor = AppColors.textMuted;
        statusIcon = Icons.cancel_outlined;
    }

    final completedOn = record.completedAt;
    final String dateText = completedOn != null
        ? 'Completed on ${formatDate(completedOn)}'
        : 'Started on ${formatDate(record.createdAt)}';
    final activities = ScreeningActivities.all;
    final result = record.result;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surfaceWhite,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.bgPage,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.assignment_turned_in_outlined,
                    color: AppColors.primaryBtn,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Screening Session #${record.id}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textHeading,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (record.ageGroup != null)
                            'Session 1 • ${ageGroupLabel(record.ageGroup!)}',
                          dateText,
                        ].join(' • '),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusBgColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 12, color: statusTextColor),
                      const SizedBox(width: 4),
                      Text(
                        record.status.label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: statusTextColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceSoft,
                borderRadius: BorderRadius.circular(8),
                border: AppShapes.inkBorder,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.category_outlined,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Modules completed or skipped: ${record.finishedActivityCount} of ${activities.length}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textHeading,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final activity in activities)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: record.statusOf(activity.id).bgColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          record.statusOf(activity.id).icon,
                          size: 11,
                          color: record.statusOf(activity.id).textColor,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            activity.title,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: record.statusOf(activity.id).textColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (record.ageGroup != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) =>
                          AssessmentRecordScreen(assessment: record),
                    ),
                  ),
                  icon: const Icon(Icons.fact_check_outlined, size: 16),
                  label: const Text('View saved responses'),
                ),
              ),
            const SizedBox(height: 10),
            const Text(
              'Screening Result:',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              result != null
                  ? [
                      'Category: ${result.resultCategory ?? 'not provided'}',
                      if (result.confidenceScore != null)
                        'Confidence: ${(result.confidenceScore! * 100).toStringAsFixed(0)}%',
                      if (result.modelVersion != null)
                        'Model: ${result.modelVersion}',
                    ].join(' • ')
                  : _noResultText(record),
              style: const TextStyle(
                fontSize: 14,
                height: 1.4,
                color: AppColors.textHeading,
              ),
            ),
            if (result != null && result.modalityScores.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                result.modalityScores.entries
                    .map(
                      (entry) =>
                          '${entry.key}: ${(entry.value * 100).toStringAsFixed(0)}%',
                    )
                    .join(' • '),
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Helper card displaying an individual attribute pill.
class _DetailPill extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _DetailPill({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textHeading,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
