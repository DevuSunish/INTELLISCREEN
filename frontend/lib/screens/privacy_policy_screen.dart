import 'package:flutter/material.dart';

const String privacyContactEmail = 'intelliscreen67@gmail.com';

/// The privacy policy: what is collected, where it is kept and how to have it
/// deleted. Keep in step with PRIVACY.md at the repo root.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const List<(String, String)> sections = [
    (
      'Who is identified',
      'Children are identified only by a participant code that you choose. '
          'No names are collected. We also keep the child\'s age, grade and gender.',
    ),
    (
      'What is collected',
      'Answers and marks from the screening activities, timings, and, only '
          'when the parent/guardian has consented, voice recordings of the reading '
          'and naming tasks.',
    ),
    (
      'Consent',
      'Voice is recorded only after a parent or guardian has consented, and the '
          'date is saved on the child\'s profile. Without consent the server refuses '
          'recordings. Consent can be withdrawn at any time on the profile.',
    ),
    (
      'Where it is stored',
      'On the INTELLISCREEN server and its database. Only the account that '
          'created a profile can see it.',
    ),
    (
      'How long recordings are kept',
      'Recordings are used to extract speech features. After that they are deleted '
          'and only the features are kept.',
    ),
    (
      'Withdrawal and deletion',
      'On the child\'s profile, "Delete all data for this child" permanently removes '
          'the profile, assessments, answers, results and recordings.',
    ),
    (
      'Not a diagnosis',
      'INTELLISCREEN is a screening aid. Its results are not a diagnosis.',
    ),
    ('Contact', 'Questions or deletion requests: $privacyContactEmail'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text(
          'Privacy policy',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                for (final (title, body) in sections) ...[
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
