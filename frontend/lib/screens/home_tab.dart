import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/child_record.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'assessment_workflow_screen.dart';
import 'child_profile_screen.dart';
import 'children_screen.dart';
import 'offline_banner.dart';
import 'privacy_policy_screen.dart';

/// A parent's home page: each child with one button to start or continue a
/// screening. Assessors have [ChildrenScreen] instead.
class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.name});

  final String name;

  Future<void> _screen(BuildContext context, ChildRecord child) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AssessmentWorkflowScreen(child: child)),
    );
    await childrenStore.load();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      // The blue top reaches behind the status bar.
      top: false,
      child: ListenableBuilder(
        listenable: childrenStore,
        builder: (context, _) => RefreshIndicator(
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: childrenStore.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              _HomeTop(name: name),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _content(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context) {
    final children = childrenStore.children;
    return [
      const OfflineBanner(),
      if (childrenStore.state == LoadState.error)
        LoadErrorCard(
          title: 'Could not load saved data',
          message: childrenStore.error ?? 'Unknown error',
          onRetry: childrenStore.load,
        )
      else if (children.isEmpty && childrenStore.state != LoadState.ready)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (children.isEmpty)
        _firstChild(context),
      if (children.isNotEmpty) ...[
        _childrenHeading(context, children.length),
        const SizedBox(height: 10),
        for (final (i, child) in children.indexed)
          _childCard(context, i, child),
      ],
    ];
  }

  Widget _firstChild(BuildContext context) => InkCard(
    color: AppColors.spark,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Add your child',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Create a profile to start the first screening.',
          style: TextStyle(fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: () => addChild(context, isAssessor: false),
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
          label: const Text('Add child'),
        ),
      ],
    ),
  );

  Widget _childrenHeading(BuildContext context, int count) => Row(
    children: [
      Expanded(
        child: Text(
          count == 1 ? 'Your child' : 'Your children',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      TextButton.icon(
        onPressed: () => addChild(context, isAssessor: false),
        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
        label: const Text('Add child'),
      ),
    ],
  );

  /// Tap the card for the child's details; the button goes to the screening.
  Widget _childCard(BuildContext context, int index, ChildRecord child) {
    const tints = [AppColors.spark, AppColors.pink, AppColors.peach];
    final progress = childrenStore.progressFor(child);
    final open = (progress?.inProgressAssessments ?? 0) > 0;
    return InkCard(
      margin: const EdgeInsets.only(bottom: 16),
      color: tints[index % tints.length],
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChildProfileScreen(child: child),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      child.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${child.grade} • ${child.ageLabel}',
                      style: const TextStyle(fontSize: 14),
                    ),
                    // "Continue" already says that a screening is open.
                    if (!open) ...[
                      const SizedBox(height: 4),
                      Text(
                        progress?.statusSummary ?? 'Status unavailable',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                semanticLabel: 'Child details',
              ),
            ],
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () => _screen(context, child),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward_rounded, size: 20),
            label: Text(open ? 'Continue Assessment' : 'New Assessment'),
          ),
        ],
      ),
    );
  }
}

/// The top of Home: the app's name, a greeting and the waving mascot on blue,
/// ending in a wave.
class _HomeTop extends StatelessWidget {
  const _HomeTop({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: CustomPaint(
      painter: const _TopPainter(),
      child: Padding(
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Wordmark(fontSize: 20),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Privacy policy',
                        icon: const Icon(
                          Icons.privacy_tip_outlined,
                          size: 20,
                          color: AppColors.surfaceWhite,
                        ),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const PrivacyPolicyScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 26, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 44),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Welcome back,',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.surfaceWhite,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$name!',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 28,
                                  height: 1.15,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.spark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Mascot(
                        size: 138,
                        mood: MascotMood.excited,
                        acts: [
                          MascotAct.wave,
                          MascotAct.play,
                          MascotAct.drink,
                          MascotAct.draw,
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _TopPainter extends CustomPainter {
  const _TopPainter();

  @override
  void paint(Canvas canvas, Size size) {
    /// Everything above a wave that is [up] from the bottom edge.
    Path above(double up, double height, double shift) {
      final path = Path()..lineTo(0, size.height - up);
      for (var i = 0; i <= 40; i++) {
        final x = i / 40;
        path.lineTo(
          size.width * x,
          size.height - up + math.sin(x * math.pi * 2 + shift) * height,
        );
      }
      return path
        ..lineTo(size.width, 0)
        ..close();
    }

    canvas
      ..drawPath(above(10, 9, 0.6), Paint()..color = AppColors.surfaceSky)
      ..drawPath(above(24, 10, 0), Paint()..color = AppColors.primary);
    // A few dots between the greeting and the mascot.
    for (final (x, y, r, color) in const [
      (0.50, 0.42, 4.0, AppColors.pink),
      (0.57, 0.30, 3.0, AppColors.lime),
      (0.93, 0.36, 4.0, AppColors.peach),
      (0.44, 0.76, 3.0, AppColors.surfaceSky),
    ]) {
      canvas.drawCircle(
        Offset(size.width * x, size.height * y),
        r,
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_TopPainter old) => false;
}
