import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../services/child_names.dart';
import '../theme/app_colors.dart';
import '../widgets/mascot.dart';
import 'offline_banner.dart';
import '../models/child_record.dart';
import 'add_child_screen.dart';
import 'child_profile_screen.dart';
import 'pastel_tile.dart';

/// Adds a child: a parent creates the profile, an assessor uses a parent's
/// invitation link.
Future<void> addChild(BuildContext context, {required bool isAssessor}) async {
  if (isAssessor) return _useInvitation(context);
  final saved = await Navigator.of(context)
      .push<bool>(MaterialPageRoute(builder: (_) => const AddChildScreen()));
  if (saved == true) await childrenStore.load();
}

Future<void> _useInvitation(BuildContext context) async {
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

  @override
  Widget build(BuildContext context) {
    const Color primaryTeal = AppColors.primaryBtn;

    return Scaffold(
      backgroundColor: AppColors.pageLilac,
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
            fontSize: 18,
            fontWeight: FontWeight.w800,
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
        onPressed: () => addChild(context, isAssessor: widget.isAssessor),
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
                    Text(
                      state == LoadState.ready
                          ? '${children.length} ${children.length == 1 ? 'child' : 'children'}'
                          : 'Loading profiles…',
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 12),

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
                          child: Column(
                            children: [
                              const Mascot(size: 130, mood: MascotMood.curious),
                              const SizedBox(height: 16),
                              Text(
                                widget.isAssessor
                                    ? 'No children yet. Ask a parent for an invitation link, then tap "Use invitation".'
                                    : 'No children yet. Tap "Add Child" to create one.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      for (final (i, child) in children.indexed)
                        PastelTile(
                          index: i,
                          icon: Icons.child_care_rounded,
                          title: child.name,
                          lines: [
                            if (child.hasName) child.participantCode,
                            '${child.grade} • ${child.ageLabel}',
                          ],
                          tag:
                              childrenStore.progressFor(child)?.statusSummary ??
                              'Status unavailable',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ChildProfileScreen(child: child),
                            ),
                          ),
                        ),

                    // Room for the button that floats over the list.
                    const SizedBox(height: 80),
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
        border: Border.all(color: AppColors.border, width: 1.5),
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
