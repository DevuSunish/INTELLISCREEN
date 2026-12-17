import 'package:flutter/material.dart';

import '../models/child_record.dart';
import '../models/json_utils.dart';
import '../theme/app_colors.dart';
import 'assessment_record_screen.dart';
import 'assessment_workflow_screen.dart';
import 'children_screen.dart' show LoadErrorCard;

/// Every saved screening of the account's children. A finished one opens its
/// results; an open one is continued.
class AssessmentsScreen extends StatelessWidget {
  const AssessmentsScreen({super.key});

  Future<void> _run(BuildContext context, ChildRecord child) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AssessmentWorkflowScreen(child: child)),
    );
    await childrenStore.load();
  }

  Future<void> _new(BuildContext context) async {
    final children = childrenStore.children;
    if (children.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a child on the Children tab first.')),
      );
      return;
    }
    final child = await showModalBottomSheet<ChildRecord>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Which child?')),
            for (final child in children)
              ListTile(
                leading: const Icon(Icons.child_care_rounded),
                title: Text(child.name),
                subtitle: Text(child.participantCode),
                onTap: () => Navigator.of(context).pop(child),
              ),
          ],
        ),
      ),
    );
    if (child != null && context.mounted) await _run(context, child);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceSoft,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'Assessments',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textHeading,
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-assessment',
        backgroundColor: AppColors.primaryBtn,
        foregroundColor: AppColors.surfaceWhite,
        onPressed: () => _new(context),
        icon: const Icon(Icons.add_task_rounded),
        label: const Text('New Assessment'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListenableBuilder(
              listenable: childrenStore,
              builder: (context, _) {
                final saved = [
                  for (final child in childrenStore.children)
                    for (final record
                        in childrenStore.progressFor(child)?.history ??
                            const <AssessmentSummary>[])
                      (child, record),
                ]..sort((a, b) => b.$2.createdAt.compareTo(a.$2.createdAt));

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    if (childrenStore.state == LoadState.error)
                      LoadErrorCard(
                        title: 'Could not load assessments',
                        message: childrenStore.error ?? 'Unknown error',
                        onRetry: childrenStore.load,
                      )
                    else if (saved.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Text(
                          'No assessments yet. Tap "New Assessment" to start one.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ),
                    for (final (child, record) in saved)
                      _tile(context, child, record),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    ChildRecord child,
    AssessmentSummary record,
  ) {
    final open = record.status == AssessmentStatus.inProgress;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surfaceWhite,
      child: ListTile(
        leading: Icon(
          open ? Icons.pending_outlined : Icons.check_circle_outline_rounded,
          color: AppColors.primaryBtn,
        ),
        title: Text(child.name),
        subtitle: Text(
          '${formatDate(record.createdAt)} • ${record.status.label}\n'
          '${open ? 'Tap to continue' : 'Tap to see results'}',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: open
            ? () => _run(context, child)
            : record.ageGroup == null
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AssessmentRecordScreen(assessment: record),
                ),
              ),
      ),
    );
  }
}
