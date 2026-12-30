import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/adaptive.dart';
import '../models/child_record.dart';
import '../services/api_client.dart';
import '../theme/app_colors.dart';
import '../widgets/celebration.dart';
import '../widgets/fit_whole.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';
import 'children_screen.dart';

/// One adaptive test: what the adult does, the questions one by one, and the
/// level reached. The adult marks each answer; the child gets no marks.
class AdaptiveTestScreen extends StatefulWidget {
  const AdaptiveTestScreen({
    super.key,
    required this.child,
    required this.skill,
  });

  final ChildRecord child;
  final AdaptiveSkill skill;

  @override
  State<AdaptiveTestScreen> createState() => _AdaptiveTestScreenState();
}

class _AdaptiveTestScreenState extends State<AdaptiveTestScreen> {
  final _typed = TextEditingController();
  AdaptiveTest? _test;
  AdaptiveRun? _run;
  AdaptiveResult? _result;
  String? _error;
  bool _saving = false;

  AdaptiveSkill get skill => widget.skill;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final test = await childrenStore.api.getAdaptiveTest(
        widget.child.backendId,
        skill,
      );
      if (mounted) setState(() => _test = test);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  void _answer(bool correct) {
    setState(() => _run!.answer(correct: correct));
    _typed.clear();
    if (_run!.finished) _save();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await childrenStore.api.saveAdaptiveTest(
        widget.child.backendId,
        _run!,
      );
      if (!mounted) return;
      setState(() => _result = result);
      showSmallCelebration(Overlay.of(context));
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _leave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stop this test?'),
        content: const Text('The answers so far will not be saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Continue the test'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _run == null || _result != null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(title: Text(skill.title)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: _page(),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _page() {
    final run = _run;
    if (_result case final result?) return _done(result);
    if (run != null && !run.finished) return _question(run);
    if (_error case final error?) {
      return Center(
        child: LoadErrorCard(
          title: run == null
              ? 'Could not open the test'
              : 'Could not save the test',
          message: error,
          onRetry: run == null ? _load : _save,
        ),
      );
    }
    if (_test == null || _saving || run != null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _scroll([
      Center(
        child: Mascot(
          size: 130,
          acts: [
            switch (skill) {
              AdaptiveSkill.memory => MascotAct.think,
              AdaptiveSkill.sounds => MascotAct.speak,
              AdaptiveSkill.reading => MascotAct.read,
              AdaptiveSkill.spelling => MascotAct.write,
            },
          ],
        ),
      ),
      const SizedBox(height: 10),
      InkCard(
        color: skill.color,
        child: Text(switch (skill) {
          AdaptiveSkill.memory =>
            'Keep the screen away from the child. Read the numbers aloud, '
                'one each second. Then type exactly what the child says.',
          AdaptiveSkill.sounds =>
            'Read each question aloud. The answer is shown for you, so keep '
                'the screen away from the child.',
          AdaptiveSkill.reading =>
            'Show the screen to the child. The child reads each word aloud, '
                'and you mark the answer.',
          AdaptiveSkill.spelling =>
            'Provide paper and a pencil. Keep the screen away from the '
                'child. Read the word and its sentence aloud, and mark the '
                'word the child writes.',
        }, style: const TextStyle(fontSize: 18, height: 1.5)),
      ),
      const SizedBox(height: 14),
      const Text(
        'The questions become harder or easier with the answers. Do not tell '
        'the child whether an answer is right.',
        style: TextStyle(fontSize: 14, height: 1.45),
      ),
      const SizedBox(height: 18),
      ElevatedButton(
        onPressed: () => setState(() => _run = AdaptiveRun(_test!)),
        child: const Text('Start'),
      ),
    ]);
  }

  Widget _scroll(List<Widget> children) => Center(
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _question(AdaptiveRun run) {
    final number = run.answers.length + 1;
    final question = run.question;
    final (label, large, small) = switch (skill) {
      AdaptiveSkill.memory => ('Read aloud', question.ask, null),
      AdaptiveSkill.sounds => (
        'Read aloud',
        question.ask,
        'Answer: ${question.answer}',
      ),
      AdaptiveSkill.reading => ('Read this word', question.ask, null),
      AdaptiveSkill.spelling => (
        'Read aloud, the child writes the word',
        question.answer,
        '"${question.ask}"',
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Question $number of ${run.test.questions}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        PaginationDots(count: run.test.questions, page: number - 1),
        const SizedBox(height: 12),
        Expanded(
          child: InkCard(
            child: FitWhole(
              largest: 1.4,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkChip(label, color: skill.color),
                  const SizedBox(height: 16),
                  Text(
                    large,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: skill == AdaptiveSkill.sounds ? 24 : 40,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                  if (small != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      small,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, height: 1.4),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (skill == AdaptiveSkill.memory) ...[
          TextField(
            controller: _typed,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(12),
            ],
            decoration: const InputDecoration(labelText: 'What the child said'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton(
                onPressed: () => _answer(false),
                child: const Text('No answer'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: _typed,
                  builder: (context, value, _) => ElevatedButton(
                    onPressed: value.text.isEmpty
                        ? null
                        : () => _answer(value.text == question.answer),
                    child: const Text('Next'),
                  ),
                ),
              ),
            ],
          ),
        ] else
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _answer(false),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('Not right'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _answer(true),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Right'),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _done(AdaptiveResult result) => _scroll([
    const Center(
      child: Mascot(
        size: 150,
        mood: MascotMood.excited,
        acts: [MascotAct.wave, MascotAct.play],
      ),
    ),
    const SizedBox(height: 12),
    InkCard(
      color: AppColors.spark,
      child: Column(
        children: [
          const Text(
            'Test finished',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            result.endLevel == result.startLevel
                ? 'Stays at level ${result.endLevel}'
                : 'From level ${result.startLevel} to level ${result.endLevel}',
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 4),
          const Text(
            'The next test begins there.',
            style: TextStyle(fontSize: 14),
          ),
        ],
      ),
    ),
    const SizedBox(height: 18),
    ElevatedButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('Done'),
    ),
  ]);
}
