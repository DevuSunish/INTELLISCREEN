import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/child_api_service.dart';
import 'privacy_policy_screen.dart';

/// Registers a child profile in the backend, owned by the signed-in account.
/// Only a participant code, age, gender and grade are stored; no names.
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

  final TextEditingController _codeController = TextEditingController();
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
    _codeController.dispose();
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
        participantCode: _codeController.text.trim(),
        ageYears: int.parse(_ageController.text.trim()),
        gender: _selectedGender,
        grade: _selectedGrade,
        audioConsent: _audioConsent,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF0D9488),
          behavior: SnackBarBehavior.floating,
          content: Text('Profile saved: ${child.participantCode}'),
        ),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
          content: Text('Could not save profile: $error'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static const _labelStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: Color(0xFF334155),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F172A)),
          tooltip: 'Return to Children',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Add Child Profile',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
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
                    // Privacy Notice Banner
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: Color(0xFF166534),
                            size: 18,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Use a participant code, not the child\'s name. Only the code, age, '
                              'gender and grade are saved, and only your account can see this profile.',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.35,
                                color: Color(0xFF166534),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Main Form Card
                    Card(
                      elevation: 1,
                      shadowColor: const Color(0x0D000000),
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Participant Information',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 20),

                            const Text(
                              'Participant Code *',
                              style: _labelStyle,
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _codeController,
                              maxLength: 50,
                              decoration: const InputDecoration(
                                hintText: 'e.g., P-001',
                                counterText: '',
                                prefixIcon: Icon(
                                  Icons.badge_outlined,
                                  size: 20,
                                ),
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? 'Please enter a participant code'
                                  : null,
                            ),
                            const SizedBox(height: 18),

                            const Text('Age (Years) *', style: _labelStyle),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _ageController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                hintText: '3 - 18',
                                prefixIcon: Icon(Icons.cake_outlined, size: 20),
                              ),
                              validator: (value) {
                                final int? parsed = int.tryParse(
                                  value?.trim() ?? '',
                                );
                                if (parsed == null ||
                                    parsed < 3 ||
                                    parsed > 18) {
                                  return 'Enter an age from 3 to 18';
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
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: const Text(
                                'Voice is recorded during reading and naming tasks. Without '
                                'consent the child can still do the other tasks, and consent '
                                'can be added later on the profile.',
                                style: TextStyle(fontSize: 11, height: 1.35),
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
                                backgroundColor: const Color(0xFF0D9488),
                                foregroundColor: Colors.white,
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _saving ? null : _save,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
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
                                foregroundColor: const Color(0xFF64748B),
                                side: const BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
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
