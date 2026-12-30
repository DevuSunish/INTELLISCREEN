import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../services/child_names.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'offline_banner.dart';
import '../models/child_record.dart';
import 'add_child_screen.dart';
import 'assessment_workflow_screen.dart';
import 'child_profile_screen.dart';
import 'progress_screen.dart';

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

/// Where a child stands, in the order an assessor needs them.
enum ChildStatus {
  inProgress('In progress', AppColors.peach),
  notStarted('Not started', AppColors.lavender),
  completed('Completed', AppColors.spark);

  const ChildStatus(this.label, this.color);

  final String label;
  final Color color;

  /// Null when the child's progress is not loaded.
  static ChildStatus? of(ChildRecord child) {
    final progress = childrenStore.progressFor(child);
    if (progress == null) return null;
    if (progress.inProgressAssessments > 0) return inProgress;
    return progress.completedAssessments > 0 ? completed : notStarted;
  }
}

/// An assessor's list of children, with search and a filter by status. It is
/// used twice: the Children tab starts screenings, the Progress tab opens a
/// child's past screenings.
class ChildrenScreen extends StatefulWidget {
  const ChildrenScreen({super.key, this.forProgress = false});

  final bool forProgress;

  @override
  State<ChildrenScreen> createState() => _ChildrenScreenState();
}

class _ChildrenScreenState extends State<ChildrenScreen> {
  String _search = '';
  ChildStatus? _filter;

  Future<void> _open(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    await childrenStore.load();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListenableBuilder(
          listenable: childrenStore,
          builder: (context, _) => RefreshIndicator(
            onRefresh: childrenStore.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: _content(),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _content() {
    final all = childrenStore.children;
    final search = _search.trim().toLowerCase();
    final shown =
        all
            .where(
              (c) =>
                  (_filter == null || ChildStatus.of(c) == _filter) &&
                  '${c.name} ${c.participantCode} ${c.grade}'
                      .toLowerCase()
                      .contains(search),
            )
            .toList()
          ..sort((a, b) {
            int rank(ChildRecord c) =>
                ChildStatus.of(c)?.index ?? ChildStatus.values.length;
            final byStatus = rank(a).compareTo(rank(b));
            return byStatus != 0
                ? byStatus
                : a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
    return [
      if (!widget.forProgress) const OfflineBanner(),
      Row(
        children: [
          Expanded(
            child: Text(
              widget.forProgress ? 'Progress & Report' : 'Children',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
          ),
          if (!widget.forProgress)
            TextButton.icon(
              onPressed: () => addChild(context, isAssessor: true),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Use invitation'),
            ),
        ],
      ),
      const SizedBox(height: 10),
      if (childrenStore.state == LoadState.error) ...[
        LoadErrorCard(
          title: 'Could not load the children',
          message: childrenStore.error ?? 'Unknown error',
          onRetry: childrenStore.load,
        ),
        const SizedBox(height: 14),
      ],
      if (all.isEmpty) ...[
        if (childrenStore.state == LoadState.ready)
          _message(
            widget.forProgress
                ? 'Progress appears here once a child is added.'
                : 'No children yet. Ask a parent for an invitation link, then '
                      'tap "Use invitation".',
          )
        else if (childrenStore.state != LoadState.error)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          ),
      ] else ...[
        TextField(
          onChanged: (value) => setState(() => _search = value),
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Search name, code or grade',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final status in [null, ...ChildStatus.values])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _filterChip(status, all),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (shown.isEmpty) _message('No child matches.'),
        if (shown.isNotEmpty)
          InkCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, child) in shown.indexed) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 70, endIndent: 16),
                  _row(child),
                ],
              ],
            ),
          ),
      ],
    ];
  }

  /// How many children have this status; tap to show only those.
  Widget _filterChip(ChildStatus? status, List<ChildRecord> all) {
    final selected = _filter == status;
    final count = status == null
        ? all.length
        : all.where((c) => ChildStatus.of(c) == status).length;
    return ChoiceChip(
      label: Text('${status?.label ?? 'All'}  $count'),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w600,
        color: selected ? AppColors.surfaceWhite : AppColors.navy,
      ),
      showCheckmark: false,
      selected: selected,
      selectedColor: AppColors.navy,
      onSelected: (_) => setState(() => _filter = status),
    );
  }

  Widget _message(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      children: [
        const Mascot(size: 110, mood: MascotMood.curious),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted),
        ),
      ],
    ),
  );

  Widget _row(ChildRecord child) {
    final status = ChildStatus.of(child);
    return InkWell(
      onTap: () => _open(
        widget.forProgress
            ? ProgressScreen(child: child)
            : ChildProfileScreen(child: child),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
        child: Row(
          children: [
            ExcludeSemantics(
              child: CircleAvatar(
                radius: 20,
                backgroundColor: status?.color ?? AppColors.surfaceSoft,
                child: Text(
                  child.name.characters.first.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    child.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${child.grade} • ${child.ageLabel}\n'
                    '${status?.label ?? 'Status unavailable'}',
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (widget.forProgress)
              const Icon(Icons.chevron_right_rounded, semanticLabel: 'Open')
            else if (status == ChildStatus.inProgress)
              ElevatedButton(
                onPressed: () => _open(AssessmentWorkflowScreen(child: child)),
                child: const Text('Continue'),
              )
            else
              TextButton(
                onPressed: () => _open(AssessmentWorkflowScreen(child: child)),
                child: const Text('Start'),
              ),
          ],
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
