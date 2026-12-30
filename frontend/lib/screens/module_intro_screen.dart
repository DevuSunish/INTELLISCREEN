import 'dart:async';

import 'package:flutter/material.dart';

import '../models/assessment_activity.dart';
import '../models/assessment_content.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';

/// A module's opening: its title, then its guide and rules. "Show Questions"
/// moves on to [questions].
class ModuleIntroScreen extends StatefulWidget {
  const ModuleIntroScreen({
    super.key,
    required this.activity,
    required this.content,
    required this.questions,
  });

  final AssessmentActivity activity;
  final AssessmentContent content;
  final WidgetBuilder questions;

  /// How long the title stays before the rules appear.
  static const titleTime = Duration(seconds: 2);

  @override
  State<ModuleIntroScreen> createState() => _ModuleIntroScreenState();
}

class _ModuleIntroScreenState extends State<ModuleIntroScreen> {
  bool _rules = false;

  /// Which rule is on screen; they are shown one at a time.
  int _step = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(ModuleIntroScreen.titleTime, _showRules);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _showRules() {
    _timer?.cancel();
    if (!mounted || _rules) return;
    setState(() => _rules = true);
  }

  void _showQuestions() {
    final questions = widget.questions;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (context, _, _) => questions(context),
        transitionsBuilder: (context, animation, _, child) =>
            _slideIn(child, animation),
      ),
    );
  }

  static Widget _slideIn(Widget child, Animation<double> animation) =>
      FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: animation.drive(
            Tween(
              begin: const Offset(0.25, 0),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
          ),
          child: child,
        ),
      );

  /// What the assessor reads aloud and how the module is run.
  List<(String, String)> get _guide {
    final content = widget.content;
    switch (widget.activity.id) {
      case 'reading':
        return [
          ('Say', content.reading.script),
          ('Rules', 'The child reads aloud while the voice is recorded.'),
        ];
      case 'phonological':
        return [
          (
            'Rules',
            'Read each question aloud. Mark every answer Correct, Incorrect '
                'or Not Attempted.',
          ),
        ];
      case 'ran':
        return [
          ('Say', content.ran.script),
          ('Then', content.ran.goScript),
          ('Rules', 'Items are named from left to right, with recording on.'),
        ];
      case 'memory':
        return [
          ('Say', content.memory.script),
          ('Rules', 'Read out each set of numbers, with recording on.'),
        ];
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _rules ? AppColors.surfaceSoft : AppColors.pageLilac,
      appBar: AppBar(),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          transitionBuilder: _slideIn,
          child: _rules ? _rulePage() : _titlePage(),
        ),
      ),
    );
  }

  Widget _titlePage() {
    return GestureDetector(
      key: const ValueKey('title'),
      behavior: HitTestBehavior.opaque,
      onTap: _showRules,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Mascot(size: 190, mood: MascotMood.excited),
              const SizedBox(height: 20),
              Icon(widget.activity.icon, size: 40, color: AppColors.navy),
              const SizedBox(height: 12),
              Text(
                widget.activity.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textHeading,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rulePage() {
    final guide = _guide;
    final (label, text) = guide[_step];
    final last = _step == guide.length - 1;
    return Column(
      key: ValueKey('rule $_step'),
      children: [
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(20),
                children: [
                  HighlightHeadline(
                    'Before you start:',
                    highlight: widget.activity.shortTitle,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Guide ${_step + 1} of ${guide.length}',
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 16),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      DoodleArrow(size: 40),
                      SizedBox(width: 8),
                      Mascot(size: 90, mood: MascotMood.curious),
                      SizedBox(width: 16),
                    ],
                  ),
                  InkCard(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkChip(label, color: AppColors.lavender),
                        const SizedBox(height: 8),
                        Text(
                          text,
                          style: const TextStyle(
                            fontSize: 20,
                            height: 1.6,
                            color: AppColors.textHeading,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        BottomDock(
          header: PaginationDots(count: guide.length, page: _step),
          child: Row(
            children: [
              if (_step > 0) ...[
                OutlinedButton(
                  onPressed: () => setState(() => _step--),
                  child: const Text('Back'),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: last
                      ? _showQuestions
                      : () => setState(() => _step++),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: Text(last ? 'Show Questions' : 'Next'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
