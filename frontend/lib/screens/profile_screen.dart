import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/child_record.dart';
import '../models/user_role.dart';
import '../services/api_client.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'edit_account_screens.dart';
import 'onboarding_screen.dart';
import 'privacy_policy_screen.dart';

/// The same as `version` in pubspec.yaml; a test compares them.
const appVersion = '1.0.0';

/// The signed-in account: who it is, its settings, help, privacy and
/// Sign Out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.name,
    required this.email,
    required this.role,
    required this.onSignOut,
    this.onEdited,
  });

  final String name;
  final String email;
  final UserRole role;
  final VoidCallback onSignOut;

  /// The account may have changed.
  final VoidCallback? onEdited;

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
          'results, handwriting photos and voice recordings. It cannot be '
          'undone.',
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

  Future<void> _open(BuildContext context, Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    onEdited?.call();
  }

  Future<void> _signOut(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You can sign in again at any time.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Yes, sign out'),
          ),
        ],
      ),
    );
    if (sure == true) onSignOut();
  }

  Future<void> _copyContact(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(const ClipboardData(text: privacyContactEmail));
    messenger.showSnackBar(
      const SnackBar(content: Text('The email address was copied.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthSession.instance.user;
    final isParent = role != UserRole.assessor;
    return Scaffold(
      backgroundColor: AppColors.surfaceSoft,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _header(),
                _section('Account', [
                  _row(
                    Icons.edit_outlined,
                    'Edit profile',
                    detail: user?.phone ?? 'Name and phone number',
                    onTap: () => _open(context, const EditProfileScreen()),
                  ),
                  if (user?.usesGoogle ?? false)
                    _row(
                      Icons.verified_user_outlined,
                      'Signed in with Google',
                      detail: 'Your password is kept by Google',
                    )
                  else
                    _row(
                      Icons.lock_outline_rounded,
                      'Change password',
                      onTap: () => _open(context, const ChangePasswordScreen()),
                    ),
                ]),
                _section('Help', [
                  _row(
                    Icons.play_circle_outline_rounded,
                    'Show the introduction',
                    onTap: () =>
                        _open(context, const OnboardingScreen(next: null)),
                  ),
                  _row(
                    Icons.mail_outline_rounded,
                    'Contact us',
                    detail: privacyContactEmail,
                    trailing: Icons.copy_rounded,
                    onTap: () => _copyContact(context),
                  ),
                ]),
                _section('Privacy and data', [
                  _row(
                    Icons.privacy_tip_outlined,
                    'Privacy policy',
                    onTap: () => _open(context, const PrivacyPolicyScreen()),
                  ),
                  // Assessors are only invited to a child, so they cannot
                  // delete one.
                  if (isParent)
                    _row(
                      Icons.delete_outline_rounded,
                      'Delete child profile',
                      color: AppColors.danger,
                      onTap: () => _deleteChildProfile(context),
                    ),
                ]),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: () => _signOut(context),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign Out'),
                ),
                const SizedBox(height: 16),
                const Text(
                  'INTELLISCREEN $appVersion',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Who is signed in.
  Widget _header() => InkCard(
    color: AppColors.primary,
    margin: const EdgeInsets.only(bottom: 22),
    padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 60,
                    height: 60,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.spark,
                      shape: BoxShape.circle,
                      border: AppShapes.inkBorder,
                    ),
                    child: Text(
                      _initials(name),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 22,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: AppColors.surfaceWhite,
                  ),
                ),
                const SizedBox(height: 3),
                // One line: an address broken in two is hard to read.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    email,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.surfaceWhite,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                InkChip(role.label, icon: role.icon, color: AppColors.spark),
              ],
            ),
          ),
        ),
        // Sits on the lower edge of the card.
        const Mascot(size: 124, acts: [MascotAct.drink, MascotAct.read]),
        const SizedBox(width: 8),
      ],
    ),
  );

  static String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+'));
    return [words.first, if (words.length > 1) words.last]
        .where((w) => w.isNotEmpty)
        .map((w) => w.characters.first.toUpperCase())
        .join();
  }

  Widget _section(String title, List<Widget> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
      InkCard(
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.only(bottom: 20),
        child: Column(
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 56, endIndent: 16),
              row,
            ],
          ],
        ),
      ),
    ],
  );

  Widget _row(
    IconData icon,
    String title, {
    String? detail,
    Color color = AppColors.navy,
    IconData trailing = Icons.chevron_right_rounded,
    VoidCallback? onTap,
  }) => ListTile(
    leading: Icon(icon, color: color),
    title: Text(
      title,
      style: TextStyle(fontWeight: FontWeight.w600, color: color),
    ),
    subtitle: detail == null ? null : Text(detail),
    trailing: onTap == null ? null : Icon(trailing, size: 22),
    onTap: onTap,
  );
}
