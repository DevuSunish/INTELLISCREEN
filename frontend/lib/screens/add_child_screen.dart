import 'package:flutter/material.dart';

import '../models/assessment_content.dart';
import '../theme/app_colors.dart';
import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../services/child_names.dart';
import 'privacy_policy_screen.dart';

/// Registers a child profile in the backend, owned by the signed-in account.
/// The server gets age, gender and grade and makes a code. The name stays on
/// this device.
/// Pops with `true` after the profile was saved.
class AddChildScreen extends StatefulWidget {
  const AddChildScreen({super.key, this.api});

  final ChildApiService? api;

  @override
  State<AddChildScreen> createState() => _AddChildScreenState();
}

class _AddChildScreenState extends State<AddChildScreen> {
  final _formKey = GlobalKey<FormState>();
  late final ChildApiService _api = widget.api ?? ChildApiService();
  bool _saving = false;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ageController = TextEditingController();

  String? _selectedGrade;
  String _selectedGender = 'Prefer not to say';
  bool _audioConsent = false;

  static const List<String> _gradeOptions = [
    'Pre-K',
    'Kindergarten',
    'Grade 1',
    'Grade 2',
    'Grade 3',
    'Grade 4',
    'Grade 5',
    'Grade 6',
    'Grade 7',
    'Grade 8',
    'Grade 9',
    'Grade 10',
    'Other / Specialized',
  ];

  static const List<String> _genderOptions = [
    'Female',
    'Male',
    'Non-binary / Other',
    'Prefer not to say',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final child = await _api.createChild(
        ageYears: int.parse(_ageController.text.trim()),
        gender: _selectedGender,
        grade: _selectedGrade,
        audioConsent: _audioConsent,
      );
      await ChildNames.shared.save(child.id, _nameController.text);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppColors.primaryBtn,
          behavior: SnackBarBehavior.floating,
          content: Text('Profile saved. Child code: ${child.participantCode}'),
        ),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
          content: Text('Could not save profile: $error'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static const _labelStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textHeading,
  );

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
          tooltip: 'Return to Children',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Add Child Profile',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textHeading,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Main Form Card
                    Card(
                      color: AppColors.surfaceWhite,
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Child Information',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textHeading,
                              ),
                            ),
                            const SizedBox(height: 20),

                            const Text('Child Name *', style: _labelStyle),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _nameController,
                              maxLength: 50,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                counterText: '',
                                prefixIcon: Icon(
                                  Icons.badge_outlined,
                                  size: 20,
                                ),
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? "Please enter the child's name"
                                  : null,
                            ),
                            const SizedBox(height: 18),

                            const Text('Age (Years) *', style: _labelStyle),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _ageController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                hintText: '5 - 15',
                                prefixIcon: Icon(Icons.cake_outlined, size: 20),
                              ),
                              validator: (value) {
                                final int? parsed = int.tryParse(
                                  value?.trim() ?? '',
                                );
                                if (parsed == null ||
                                    ageGroupForAge(parsed) == null) {
                                  return 'Enter an age from 5 to 15';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 18),

                            const Text('Grade of Study *', style: _labelStyle),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              initialValue: _selectedGrade,
                              decoration: const InputDecoration(
                                prefixIcon: Icon(
                                  Icons.school_outlined,
                                  size: 20,
                                ),
                              ),
                              items: [
                                for (final grade in _gradeOptions)
                                  DropdownMenuItem<String>(
                                    value: grade,
                                    child: Text(
                                      grade,
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                              ],
                              onChanged: (value) =>
                                  setState(() => _selectedGrade = value),
                              validator: (value) => value == null
                                  ? 'Please select a grade'
                                  : null,
                            ),
                            const SizedBox(height: 18),

                            const Text('Gender', style: _labelStyle),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              initialValue: _selectedGender,
                              decoration: const InputDecoration(
                                prefixIcon: Icon(
                                  Icons.person_outline_rounded,
                                  size: 20,
                                ),
                              ),
                              items: [
                                for (final gender in _genderOptions)
                                  DropdownMenuItem<String>(
                                    value: gender,
                                    child: Text(
                                      gender,
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                              ],
                              onChanged: (value) => setState(
                                () => _selectedGender =
                                    value ?? 'Prefer not to say',
                              ),
                            ),
                            const SizedBox(height: 18),

                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _audioConsent,
                              onChanged: (value) => setState(
                                () => _audioConsent = value ?? false,
                              ),
                              title: const Text(
                                'The parent/guardian consents to audio recording',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const PrivacyPolicyScreen(),
                                  ),
                                ),
                                child: const Text('Read the privacy policy'),
                              ),
                            ),
                            const SizedBox(height: 10),

                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryBtn,
                                foregroundColor: AppColors.surfaceWhite,
                                minimumSize: const Size.fromHeight(48),
                              ),
                              onPressed: _saving ? null : _save,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.surfaceWhite,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.person_add_alt_1_rounded,
                                      size: 18,
                                    ),
                              label: Text(
                                _saving ? 'Saving...' : 'Save Profile',
                              ),
                            ),
                            const SizedBox(height: 12),

                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.textMuted,
                                side: const BorderSide(color: AppColors.border),
                                minimumSize: const Size.fromHeight(48),
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('Cancel'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
