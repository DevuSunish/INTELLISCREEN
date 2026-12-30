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

  static const _readAloud = 'Read aloud to the child';

  /// How to run the module, for the parent or assessor: its purpose, the
  /// procedure, the words to read aloud, and what is recorded or marked.
  List<(String, String)> get _guide {
    final content = widget.content;
    switch (widget.activity.id) {
      case 'reading':
        return [
          (
            'Purpose',
            'This activity records how the child reads a short passage aloud.',
          ),
          (
            'Procedure',
            'Read the instruction to the child. Select Start Recording before '
                'the child begins, and Stop & Save when the passage is finished.',
          ),
          (_readAloud, '"${content.reading.script}"'),
          (
            'Recording',
            'An audio recording is required to complete this module. A quiet '
                'room is recommended.',
          ),
        ];
      case 'phonological':
        return [
          (
            'Purpose',
            'This activity records how the child identifies and works with the '
                'sounds in spoken words.',
          ),
          (
            'Procedure',
            'Read each question aloud and allow the child to respond. Present '
                'the questions one at a time, in the order shown.',
          ),
          (
            'Scoring',
            'If answer options are shown, select the option the child gives. '
                'Otherwise, mark the response Correct or Incorrect. If the child '
                'does not respond, select Not attempted. Every item must be '
                'marked; remarks are optional.',
          ),
        ];
      case 'ran':
        return [
          (
            'Purpose',
            'This activity records how quickly and accurately the child names a '
                'series of familiar items.',
          ),
          (
            'Procedure',
            'Read the instruction to the child. Say "${content.ran.goScript}" and '
                'select Start. The child names the items from left to right. '
                'Select Stop & Save after the last item.',
          ),
          (_readAloud, '"${content.ran.script}"'),
          (
            'Recording',
            'The time and an audio recording are saved together. Both are '
                'required to complete this module.',
          ),
        ];
      case 'memory':
        return [
          (
            'Purpose',
            'This activity records how accurately the child repeats sequences of '
                'numbers from memory.',
          ),
          (
            'Procedure',
            'Read each sequence aloud, one number per second, and allow the '
                'child to repeat it. Present every trial, regardless of '
                'errors. The numbers should not be visible to the child.',
          ),
          (_readAloud, '"${content.memory.script}"'),
          (
            'Recording',
            'Type the numbers exactly as the child said them, including any '
                'mistakes. Select No answer if the child does not respond. '
                'No audio is recorded.',
          ),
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
    // A phone on its side.
    final short = MediaQuery.sizeOf(context).height < 520;
    return GestureDetector(
      key: const ValueKey('title'),
      behavior: HitTestBehavior.opaque,
      onTap: _showRules,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(short ? 12 : 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Mascot(
                size: short ? 110 : 190,
                mood: MascotMood.excited,
                acts: [MascotAct.ofModule(widget.activity.id)],
              ),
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
    // A phone on its side: the text goes beside the headline.
    final short = MediaQuery.sizeOf(context).height < 520;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
      ],
    );
    final card = InkCard(
      padding: EdgeInsets.all(short ? 16 : 24),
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
    );
    return Column(
      key: ValueKey('rule $_step'),
      children: [
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: short ? 900 : 600),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(20, short ? 4 : 20, 20, 20),
                children: short
                    ? [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 2, child: heading),
                            const SizedBox(width: 20),
                            Expanded(flex: 3, child: card),
                          ],
                        ),
                      ]
                    : [
                        heading,
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Mascot(
                              size: 90,
                              acts: [MascotAct.ofModule(widget.activity.id)],
                            ),
                            const SizedBox(width: 16),
                          ],
                        ),
                        card,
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
