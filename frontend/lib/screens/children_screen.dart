import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../services/child_names.dart';
import '../theme/app_colors.dart';
import 'offline_banner.dart';
import '../models/child_record.dart';
import 'add_child_screen.dart';
import 'child_profile_screen.dart';

/// Screen displaying the list of registered child profiles.
/// Profiles and their status are loaded from the backend.
class ChildrenScreen extends StatefulWidget {
  const ChildrenScreen({
    super.key,
    this.showBack = true,
    this.isAssessor = false,
  });

  /// False when shown as a tab of the bottom bar.
  final bool showBack;

  /// An assessor adds children by invitation; a parent creates them.
  final bool isAssessor;

  @override
  State<ChildrenScreen> createState() => _ChildrenScreenState();
}

class _ChildrenScreenState extends State<ChildrenScreen> {
  @override
  void initState() {
    super.initState();
    if (childrenStore.state != LoadState.ready) {
      childrenStore.load();
    }
  }

  Future<void> _useInvitation() async {
    final messenger = ScaffoldMessenger.of(context);
    var pasted = '';
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Use invitation'),
        content: TextField(
          autofocus: true,
          decoration: const InputDecoration(
            labelText: "Paste the parent's invitation link",
          ),
          onChanged: (value) => pasted = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(pasted),
            child: const Text('Add child'),
          ),
        ],
      ),
    );
    if (text == null) return;
    final code = inviteCodeFrom(text);
    if (code == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('That is not an invitation link.')),
      );
      return;
    }
    try {
      final child = await ChildApiService().acceptInvite(code);
      final name = nameFromLink(text);
      if (name != null) await ChildNames.shared.save(child.id, name);
      messenger.showSnackBar(const SnackBar(content: Text('Child added.')));
      await childrenStore.load();
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryTeal = AppColors.primaryBtn;

    return Scaffold(
      backgroundColor: AppColors.surfaceSoft,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: !widget.showBack
            ? null
            : IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.textHeading,
                ),
                tooltip: 'Return to Dashboard',
                onPressed: () => Navigator.of(context).pop(),
              ),
        title: const Text(
          'Child Profiles',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textHeading,
          ),
        ),
        actions: [
          ListenableBuilder(
            listenable: childrenStore,
            builder: (context, _) => IconButton(
              tooltip: 'Reload profiles',
              icon: const Icon(
                Icons.refresh_rounded,
                color: AppColors.textMuted,
              ),
              onPressed: childrenStore.state == LoadState.loading
                  ? null
                  : childrenStore.load,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primaryTeal,
        foregroundColor: AppColors.surfaceWhite,
        onPressed: widget.isAssessor
            ? _useInvitation
            : () async {
                final saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (context) => const AddChildScreen(),
                  ),
                );
                if (saved == true) childrenStore.load();
              },
        icon: Icon(
          widget.isAssessor
              ? Icons.link_rounded
              : Icons.person_add_alt_1_rounded,
        ),
        label: Text(widget.isAssessor ? 'Use invitation' : 'Add Child'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListenableBuilder(
              listenable: childrenStore,
              builder: (context, _) {
                final children = childrenStore.children;
                final state = childrenStore.state;

                return ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 20,
                  ),
                  children: [
                    const OfflineBanner(),
                    // Header Card
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceWhite,
                        borderRadius: BorderRadius.circular(24),

                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.shadow,
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceSky,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.people_alt_rounded,
                                  color: primaryTeal,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Registered Learners',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textHeading,
                                      ),
                                    ),
                                    Text(
                                      state == LoadState.ready
                                          ? '${children.length} Profiles'
                                          : 'Loading profiles…',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Select a child to view their profile, screening history, and progress.',
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    const SizedBox(height: 16),

                    // Section Heading
                    Row(
                      children: [
                        const Text(
                          'Learner Roster',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textHeading,
                          ),
                        ),
                        const Spacer(),
                        if (state == LoadState.ready)
                          Text(
                            'Showing ${children.length} profiles',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // List of Child Profile Cards
                    if (state == LoadState.loading || state == LoadState.idle)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (state == LoadState.error)
                      LoadErrorCard(
                        title: 'Could not load child profiles',
                        message: childrenStore.error ?? 'Unknown error',
                        onRetry: childrenStore.load,
                      )
                    else if (children.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Text(
                            widget.isAssessor
                                ? 'No children yet. Ask a parent for an invitation link, then tap "Use invitation".'
                                : 'No children yet. Tap "Add Child" to create one.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      )
                    else
                      ...children.map(
                        (child) => _ChildCardItem(
                          child: child,
                          statusLabel:
                              childrenStore.progressFor(child)?.statusSummary ??
                              'Status unavailable',
                        ),
                      ),

                    const SizedBox(height: 24),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Error panel with a retry button, used where backend data failed to load.
class LoadErrorCard extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onRetry;

  const LoadErrorCard({
    super.key,
    required this.title,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.peach,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.peach),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 18,
                color: AppColors.danger,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

/// Individual card displaying a child profile item in the roster list.
class _ChildCardItem extends StatelessWidget {
  final ChildRecord child;
  final String statusLabel;

  const _ChildCardItem({required this.child, required this.statusLabel});

  @override
  Widget build(BuildContext context) {
    // Dynamic status badge styling
    Color badgeBgColor;
    Color badgeTextColor;
    IconData badgeIcon;

    if (statusLabel.contains('in progress')) {
      badgeBgColor = AppColors.bgPage;
      badgeTextColor = AppColors.primaryBtn;
      badgeIcon = Icons.pending_outlined;
    } else if (statusLabel.contains('completed')) {
      badgeBgColor = AppColors.surfaceSky;
      badgeTextColor = AppColors.primaryBtn;
      badgeIcon = Icons.check_circle_outline_rounded;
    } else {
      badgeBgColor = AppColors.surfaceSoft;
      badgeTextColor = AppColors.textMuted;
      badgeIcon = Icons.schedule_rounded;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surfaceWhite,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => ChildProfileScreen(child: child),
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: AppColors.surfaceSky,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.child_care_rounded,
                  color: AppColors.primaryBtn,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),

              // Child Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      child.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textHeading,
                      ),
                    ),
                    if (child.hasName)
                      Text(
                        child.participantCode,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textMuted,
                        ),
                      ),
                    const SizedBox(height: 4),

                    // Age & Grade Tags
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            child.grade,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textHeading,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            child.ageLabel,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Status Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBgColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(badgeIcon, size: 12, color: badgeTextColor),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              statusLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: badgeTextColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Chevron Icon
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textHint,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
