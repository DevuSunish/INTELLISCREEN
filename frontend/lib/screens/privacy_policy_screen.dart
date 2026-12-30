import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

const String privacyContactEmail = 'intelliscreen67@gmail.com';

/// The privacy policy: what is collected, where it is kept and how to have it
/// deleted. Keep in step with PRIVACY.md at the repo root.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const List<(String, String)> sections = [
    (
      'Who is identified',
      'On our server a child is only a random code. The name you type stays '
          'on your phone, is put into invitation links you send and into PDF '
          'reports you share, and is never sent to our server. '
          'We keep the child\'s age, grade and gender. A child who says their '
          'name in a voice recording can be heard in it.',
    ),
    (
      'What is collected',
      'Answers and marks from the screening activities, timings, and, only when '
          'the parent/guardian has consented, photos of the handwriting sheets '
          'and voice recordings of the reading and naming tasks. Details hidden in a photo, such as where it was '
          'taken, are removed before it is saved.',
    ),
    (
      'Your account',
      'Your name, email, role and, if you give it, phone number. With "Sign in '
          'with Google", Google tells us your name and email address; we never see '
          'your Google password.',
    ),
    (
      'Sharing',
      'A parent can invite an assessor with a one-time link. That assessor sees '
          'the child\'s profile and runs screenings, until the parent removes '
          'them. The parent can also share a PDF report, for example with a '
          'teacher. A shared PDF is outside the app and cannot be taken back.',
    ),
    (
      'Date of birth',
      'A child\'s date of birth is kept on the parent\'s phone only. The server '
          'receives the age in years.',
    ),
    (
      'Saving',
      'Answers, timings, photos and recordings are saved to our server as you go, and '
          'are restored when you return.',
    ),
    (
      'Consent',
      'Voice is recorded and handwriting is photographed only after a parent or '
          'guardian has consented to each, and the dates are saved on the '
          'child\'s profile. Without consent the server refuses recordings and '
          'photos. Consent can be withdrawn at any time on the profile.',
    ),
    (
      'Speech to text',
      'Only with a separate consent, the reading recording is sent to Deepgram, '
          'a company in the United States, which returns the words heard. We '
          'send no name or code with it, and ask Deepgram each time not to keep '
          'it or train its models with it. The words are saved with the '
          'assessment, so that they can be checked, until the profile is deleted.',
    ),
    (
      'Where it is stored',
      'On the INTELLISCREEN server and its database. Only the account that '
          'created a profile can see it.',
    ),
    (
      'How long recordings are kept',
      'Recordings are used to extract speech features. After that they are deleted '
          'and only the features and the words heard are kept.',
    ),
    (
      'Withdrawal and deletion',
      'On the Profile tab, "Delete child profile" permanently removes '
          'the profile, assessments, answers, results, photos and recordings. A '
          'single handwriting photo can be deleted where it is shown.',
    ),
    (
      'Not a diagnosis',
      'INTELLISCREEN is an educational screening and progress-monitoring tool. '
          'It records assessment data and does not make medical or psychological '
          'diagnoses.',
    ),
    ('Contact', 'Questions or deletion requests: $privacyContactEmail'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceSoft,
      appBar: AppBar(
        title: const Text(
          'Privacy policy',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textHeading,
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
                      color: AppColors.textHeading,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: AppColors.textHeading,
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
