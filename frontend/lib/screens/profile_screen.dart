import 'package:flutter/material.dart';

import '../models/child_record.dart';
import '../models/user_role.dart';
import '../services/api_client.dart';
import '../theme/app_colors.dart';
import 'privacy_policy_screen.dart';

/// The signed-in account: who it is, the privacy policy, deleting
/// a child's profile and Sign Out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.name,
    required this.email,
    required this.role,
    required this.onSignOut,
  });

  final String name;
  final String email;
  final UserRole role;
  final VoidCallback onSignOut;

  /// Choose one of the parent's children, confirm, then delete everything.
  Future<void> _deleteChildProfile(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String message) =>
        messenger.showSnackBar(SnackBar(content: Text(message)));

    final own = childrenStore.children
        .where((c) => c.isOwner && !c.isDemoRecord)
        .toList();
    if (own.isEmpty) {
      say('There is no child profile to delete.');
      return;
    }
    final child = await showModalBottomSheet<ChildRecord>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Which profile do you want to delete?')),
            for (final c in own)
              ListTile(
                leading: const Icon(Icons.child_care_rounded),
                title: Text(c.name),
                subtitle: Text('Child code: ${c.participantCode}'),
                onTap: () => Navigator.of(context).pop(c),
              ),
          ],
        ),
      ),
    );
    if (child == null || !context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${child.name}?'),
        content: const Text(
          'This permanently deletes the profile, all assessments, answers, '
          'results and voice recordings. It cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await childrenStore.deleteChild(child);
      say('All data for ${child.name} was deleted.');
    } on ApiException catch (error) {
      say('Could not delete: ${error.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget card(List<Widget> rows) => Card(
      color: AppColors.surfaceWhite,
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(children: rows),
    );
    Widget detail(IconData icon, String label, String value) => ListTile(
      leading: Icon(icon, color: AppColors.primaryBtn),
      title: Text(label),
      subtitle: Text(value),
    );

    return Scaffold(
      backgroundColor: AppColors.surfaceSoft,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'Profile',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textHeading,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: AppColors.surfaceSky,
                    child: Icon(
                      Icons.person_rounded,
                      size: 44,
                      color: AppColors.navy,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                card([
                  detail(Icons.badge_outlined, 'Name', name),
                  detail(Icons.mail_outline_rounded, 'Email', email),
                  detail(role.icon, 'Role', role.label),
                ]),
                card([
                  ListTile(
                    leading: const Icon(
                      Icons.privacy_tip_outlined,
                      color: AppColors.primaryBtn,
                    ),
                    title: const Text('Privacy policy'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    ),
                  ),
                ]),
                // Assessors are only invited to a child, so they cannot delete one.
                if (role != UserRole.assessor)
                  card([
                    ListTile(
                      leading: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.danger,
                      ),
                      title: const Text('Delete child profile'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _deleteChildProfile(context),
                    ),
                  ]),
                OutlinedButton.icon(
                  onPressed: onSignOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign Out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
