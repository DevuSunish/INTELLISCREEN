import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'progress_screen.dart';
import 'sharing_card.dart';
import '../models/child_record.dart';
import '../models/json_utils.dart';
import '../services/api_client.dart';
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
  String? _error;

  @override
  void initState() {
    super.initState();
    _progress = childrenStore.progressFor(child);
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    setState(() {
      _error = null;
    });
    try {
      final progress = await childrenStore.refreshProgress(child);
      if (mounted) setState(() => _progress = progress);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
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
    return InkCard(
      color: AppColors.pink,
      padding: EdgeInsets.zero,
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
          tooltip: 'Back',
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
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () => _navigateToAssessmentWorkflow(context),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                    label: Text(
                      (_progress?.inProgressAssessments ?? 0) > 0
                          ? 'Continue Assessment'
                          : 'New Assessment',
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Past screenings, their answers and the PDF report.
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ProgressScreen(child: child),
                      ),
                    ),
                    icon: const Icon(Icons.bar_chart_rounded, size: 20),
                    label: const Text('Progress & Report'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    LoadErrorCard(
                      title: 'Could not load saved assessments',
                      message: _error!,
                      onRetry: _loadProgress,
                    ),
                  ],
                  if (!child.isDemoRecord && child.isOwner) ...[
                    const SizedBox(height: 24),
                    SharingCard(child: child),
                    if (!_allConsented) ...[
                      const SizedBox(height: 18),
                      _privacyCard(),
                    ],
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
