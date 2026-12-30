import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/child_record.dart';
import '../services/intro_store.dart';
import '../theme/app_colors.dart';
import '../widgets/ink_card.dart';
import '../widgets/mascot.dart';

/// The introduction shown once on a new device: five pages to swipe through,
/// then [next].
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.next});

  final Widget next;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;

  static const _backgrounds = [
    AppColors.primary,
    AppColors.surfaceSoft,
    AppColors.surfaceSoft,
    AppColors.pageLilac,
    AppColors.surfaceSoft,
  ];
  static const _buttons = [
    'Get started',
    'Show me more',
    'Continue',
    'Continue',
    "Let's begin",
  ];

  bool get _hero => _page == 0;
  bool get _last => _page == _buttons.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeOutCubic,
  );

  void _finish() {
    unawaited(IntroStore().markSeen());
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (context) => widget.next),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _hero,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(_page - 1);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: _hero ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: _backgrounds[_page],
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _TopBrandBar(onBlue: _hero, onSkip: _finish),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (page) => setState(() => _page = page),
                    children: const [
                      _HeroPage(),
                      _ActivityPage(),
                      _ModulesPage(),
                      _AgesPage(),
                      _StepsPage(),
                    ],
                  ),
                ),
                Container(
                  color: _hero ? AppColors.cream : _backgrounds[_page],
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: SafeArea(
                    top: false,
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Column(
                          children: [
                            _PaginationDots(
                              count: _buttons.length,
                              page: _page,
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                                backgroundColor: _hero
                                    ? AppColors.lime
                                    : AppColors.primaryBtn,
                                foregroundColor: _hero
                                    ? AppColors.navy
                                    : AppColors.surfaceWhite,
                              ),
                              onPressed: _last
                                  ? _finish
                                  : () => _goTo(_page + 1),
                              iconAlignment: IconAlignment.end,
                              icon: const Icon(Icons.arrow_forward_rounded),
                              label: Text(_buttons[_page]),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBrandBar extends StatelessWidget {
  const _TopBrandBar({required this.onBlue, required this.onSkip});

  final bool onBlue;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final ink = onBlue ? AppColors.surfaceWhite : AppColors.navy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wordmark(
                fontSize: 20,
                color: ink,
                rays: onBlue ? AppColors.spark : AppColors.mascot,
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ink),
            onPressed: onSkip,
            child: const Text('Skip'),
          ),
        ],
      ),
    );
  }
}

class _PaginationDots extends StatelessWidget {
  const _PaginationDots({required this.count, required this.page});

  final int count;
  final int page;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Page ${page + 1} of $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == page ? 26 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == page
                    ? AppColors.navy
                    : AppColors.navy.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
        ],
      ),
    );
  }
}

/// A page's headline and text over [children]; scrolls when it does not fit.
class _IntroPage extends StatelessWidget {
  const _IntroPage({
    required this.title,
    required this.highlight,
    required this.text,
    required this.children,
  });

  final String title;
  final String highlight;
  final String text;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          children: [
            HighlightHeadline(title, highlight: highlight),
            const SizedBox(height: 10),
            Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.45,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 18),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _HeroPage extends StatelessWidget {
  const _HeroPage();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 24, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HighlightHeadline(
                        'Short activities.',
                        highlight: 'Clearer picture.',
                        color: AppColors.surfaceWhite,
                      ),
                      SizedBox(height: 14),
                      Text(
                        'Guided reading, writing and memory activities for '
                        'children aged 5 to 15.',
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.45,
                          color: AppColors.surfaceWhite,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // The mascot rises out of the cream band.
              Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned.fill(
                    top: 110,
                    child: Container(
                      decoration: const BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(32),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(
                    width: double.infinity,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: Center(
                        child: Mascot(size: 230, mood: MascotMood.excited),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityPage extends StatelessWidget {
  const _ActivityPage();

  @override
  Widget build(BuildContext context) {
    return const _IntroPage(
      title: 'One activity,',
      highlight: 'one step at a time.',
      text: 'The app tells you what to say and shows the child what to do.',
      children: [
        InkCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkChip('The child', color: AppColors.lavender),
              SizedBox(height: 12),
              Text(
                'Reads a short passage aloud.',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Mascot(size: 90, mood: MascotMood.curious),
              SizedBox(width: 12),
              DoodleArrow(),
            ],
          ),
        ),
        InkCard(
          color: AppColors.spark,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkChip('You'),
              SizedBox(height: 12),
              Text(
                'Press Start, then Stop. The app saves the rest.',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  InkChip('Reading', icon: Icons.menu_book_rounded),
                  InkChip('Timed', icon: Icons.timer_outlined),
                  InkChip('Recorded with consent', icon: Icons.mic_rounded),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The five activities; tapping one explains it.
class _ModulesPage extends StatefulWidget {
  const _ModulesPage();

  @override
  State<_ModulesPage> createState() => _ModulesPageState();
}

class _ModulesPageState extends State<_ModulesPage> {
  int _selected = 0;

  static const _short = [
    'Handwriting',
    'Reading',
    'Sounds',
    'Naming',
    'Memory',
  ];
  static const _tints = [
    AppColors.peach,
    AppColors.pink,
    AppColors.lavender,
    AppColors.surfaceSky,
    AppColors.cream,
  ];

  @override
  Widget build(BuildContext context) {
    const all = ScreeningActivities.all;
    return _IntroPage(
      title: 'Five activities,',
      highlight: 'one session.',
      text: 'Tap one to see how it works.',
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final half = (constraints.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 14,
              children: [
                for (var i = 0; i < all.length; i++)
                  SizedBox(
                    width: i == all.length - 1 ? constraints.maxWidth : half,
                    child: Semantics(
                      selected: i == _selected,
                      button: true,
                      child: InkCard(
                        color: i == _selected ? AppColors.spark : _tints[i],
                        padding: const EdgeInsets.all(14),
                        onTap: () => setState(() => _selected = i),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(all[i].icon, size: 28, color: AppColors.navy),
                            const SizedBox(height: 8),
                            Text(
                              _short[i],
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Mascot(size: 64),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                all[_selected].shortDescription,
                style: const TextStyle(fontSize: 14, height: 1.45),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A fanned stack of the age groups; tapping one opens it.
class _AgesPage extends StatefulWidget {
  const _AgesPage();

  @override
  State<_AgesPage> createState() => _AgesPageState();
}

class _AgesPageState extends State<_AgesPage> {
  int _selected = 1;

  static const _tints = [
    AppColors.peach,
    AppColors.surfaceSky,
    AppColors.pink,
    AppColors.cream,
  ];

  @override
  Widget build(BuildContext context) {
    return _IntroPage(
      title: 'Questions that match',
      highlight: "the child's age.",
      text: 'The date of birth picks the right set for you.',
      children: [
        for (final (i, group) in assessmentAgeGroups.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Transform.rotate(
              angle: i == _selected
                  ? 0
                  : i.isEven
                  ? -0.025
                  : 0.025,
              child: InkCard(
                color: i == _selected ? AppColors.spark : _tints[i % 4],
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                onTap: () => setState(() => _selected = i),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ageGroupLabel(group),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (i == _selected)
                            const Text(
                              'The same five activities, with words and '
                              'sentences chosen for this age.',
                              style: TextStyle(fontSize: 13, height: 1.4),
                            ),
                        ],
                      ),
                    ),
                    if (i == _selected) ...[
                      const SizedBox(width: 10),
                      const Mascot(size: 70, mood: MascotMood.calm),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _StepsPage extends StatelessWidget {
  const _StepsPage();

  @override
  Widget build(BuildContext context) {
    return _IntroPage(
      title: 'Three steps',
      highlight: 'to begin.',
      text: 'Pause any time. Your progress is saved.',
      children: [
        const Center(child: Mascot(size: 140)),
        InkCard(
          child: Column(
            children: [
              for (final (icon, step) in const [
                (Icons.child_care_rounded, 'Add a child'),
                (Icons.fact_check_outlined, 'Do the five activities'),
                (Icons.picture_as_pdf_outlined, 'Share the PDF report'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.olive,
                          borderRadius: BorderRadius.circular(8),
                          border: AppShapes.inkBorder,
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          step,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(icon, size: 20, color: AppColors.textMuted),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'INTELLISCREEN is a screening tool. It does not give a diagnosis.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: AppColors.textMuted),
        ),
      ],
    );
  }
}
