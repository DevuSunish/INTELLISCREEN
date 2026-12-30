import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'ink_card.dart';
import 'mascot.dart';
import 'poster.dart';

// The praise is for finishing. It never depends on the answers, so it tells
// the child nothing about how they did.

/// A short clap over the page when a module is completed. It goes away by
/// itself and does not block the page.
void showSmallCelebration(OverlayState overlay) {
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _SmallCelebration(onDone: entry.remove),
  );
  overlay.insert(entry);
}

class _SmallCelebration extends StatelessWidget {
  const _SmallCelebration({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: _Party(
      length: const Duration(milliseconds: 2200),
      onDone: onDone,
      builder: (context, seconds, still) {
        // In and out within the first and last fifth of a second.
        final shown = still
            ? 1.0
            : math.min(seconds / 0.2, (2.2 - seconds) / 0.2).clamp(0.0, 1.0);
        return Opacity(
          opacity: shown,
          child: Center(
            child: Material(
              type: MaterialType.transparency,
              child: InkCard(
                color: AppColors.spark,
                padding: const EdgeInsets.fromLTRB(28, 20, 28, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClappingMascot(size: 130, seconds: still ? null : seconds),
                    const SizedBox(height: 10),
                    Semantics(
                      liveRegion: true,
                      child: const Text(
                        'Well done!',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// A module is finished: the clapping mascot, and under it the way on.
class ModuleDoneScreen extends StatelessWidget {
  const ModuleDoneScreen({
    super.key,
    required this.title,
    this.next,
    this.onNext,
  });

  /// The module that was finished.
  final String title;

  /// The one to do now; null when all are done.
  final String? next;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 520;
    final navigator = Navigator.of(context);
    return Scaffold(
      backgroundColor: AppColors.spark,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      _Party(
                        length: const Duration(seconds: 5),
                        builder: (context, seconds, still) => ClappingMascot(
                          size: short ? 130 : 230,
                          // The hands stay together at the end.
                          seconds: still || seconds >= 5 ? null : seconds,
                        ),
                      ),
                      SizedBox(height: short ? 10 : 26),
                      Semantics(
                        liveRegion: true,
                        child: const Text(
                          'Well done!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$title is finished and saved.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            BottomDock(
              header: next == null
                  ? null
                  : Text(
                      'Next: $next',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ElevatedButton.icon(
                    onPressed: () {
                      navigator.pop();
                      if (next != null) onNext?.call();
                    },
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                    label: Text(
                      next == null ? 'Finish the assessment' : 'Next module',
                    ),
                  ),
                  if (next != null)
                    TextButton(
                      onPressed: navigator.pop,
                      child: const Text('All modules'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The whole assessment is finished: a full page with falling confetti and a
/// large jumping, clapping mascot. [saved] is the line for the adult.
class BigCelebrationScreen extends StatelessWidget {
  const BigCelebrationScreen({super.key, required this.saved});

  final String saved;

  @override
  Widget build(BuildContext context) {
    // A phone on its side.
    final short = MediaQuery.sizeOf(context).height < 520;
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: _Party(
        length: const Duration(seconds: 7),
        builder: (context, seconds, still) {
          final jump = still
              ? 0.0
              : math.sin(seconds * math.pi * 1.6).abs() *
                    (1 - seconds / 7) *
                    34;
          const headline = PosterHeadline([
            'You did it!',
          ], punchline: 'All finished!');
          final mascot = Padding(
            padding: const EdgeInsets.only(top: 36),
            child: Transform.translate(
              offset: Offset(0, -jump),
              child: ClappingMascot(
                size: short ? 170 : 250,
                seconds: still ? null : seconds,
              ),
            ),
          );
          final text = Text(
            saved,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: AppColors.surfaceWhite,
            ),
          );
          final button = ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.lime,
              foregroundColor: AppColors.navy,
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Finish'),
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                child: CustomPaint(painter: _FallingConfetti(seconds)),
              ),
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: short ? 760 : 440),
                      child: short
                          ? Row(
                              children: [
                                mascot,
                                const SizedBox(width: 28),
                                Expanded(
                                  child: Column(
                                    children: [
                                      headline,
                                      const SizedBox(height: 10),
                                      text,
                                      const SizedBox(height: 14),
                                      button,
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                headline,
                                const SizedBox(height: 12),
                                mascot,
                                const SizedBox(height: 28),
                                text,
                                const SizedBox(height: 24),
                                button,
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Runs once for [length] and gives the seconds that have passed. Nothing
/// moves when the phone is set to reduce animations.
class _Party extends StatefulWidget {
  const _Party({required this.length, required this.builder, this.onDone});

  final Duration length;
  final VoidCallback? onDone;
  final Widget Function(BuildContext context, double seconds, bool still)
  builder;

  @override
  State<_Party> createState() => _PartyState();
}

class _PartyState extends State<_Party> with SingleTickerProviderStateMixin {
  late final _time =
      AnimationController(
          vsync: this,
          duration: widget.length,
          // The small one must stay readable even with animations reduced.
          animationBehavior: AnimationBehavior.preserve,
        )
        ..addStatusListener((status) {
          if (status.isCompleted) widget.onDone?.call();
        })
        ..forward();

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _time,
    builder: (context, _) => widget.builder(
      context,
      _time.value * widget.length.inMilliseconds / 1000,
      MediaQuery.disableAnimationsOf(context),
    ),
  );
}

/// The mascot with two hands that clap three times a second. With [seconds]
/// null the hands are held together.
class ClappingMascot extends StatelessWidget {
  const ClappingMascot({super.key, required this.size, required this.seconds});

  final double size;
  final double? seconds;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _HandsPainter(
      seconds == null ? 0 : math.sin(seconds! * math.pi * 3).abs(),
    ),
    child: Mascot(size: size, mood: MascotMood.excited, hands: false),
  );
}

class _HandsPainter extends CustomPainter {
  const _HandsPainter(this.apart);

  /// 0 when the hands touch, 1 when they are furthest apart.
  final double apart;

  @override
  void paint(Canvas canvas, Size size) {
    // The mascot's own 100 x 80 grid; the hands are just below its mouth.
    canvas.scale(size.width / 100);
    final fill = Paint()..color = const Color(0xFFFF9A45);
    final ink = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..translate(50 + side * (6 + apart * 20), 72 - apart * 3)
        ..rotate(side * (0.12 + apart * 0.5));
      final palm = Rect.fromCenter(center: Offset.zero, width: 12, height: 19);
      final thumb = Rect.fromCenter(
        center: Offset(-side * 3.5, -7),
        width: 6,
        height: 9,
      );
      canvas
        ..drawOval(thumb, fill)
        ..drawOval(thumb, ink)
        ..drawOval(palm, fill)
        ..drawOval(palm, ink)
        ..restore();
    }
    // Small lines above the hands at the moment they meet.
    if (apart < 0.25) {
      for (final x in const [-9.0, 0.0, 9.0]) {
        canvas.drawLine(
          Offset(50 + x, 59 + x.abs() * 0.15),
          Offset(50 + x * 1.5, 55 + x.abs() * 0.25),
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HandsPainter old) => old.apart != apart;
}

class _FallingConfetti extends CustomPainter {
  const _FallingConfetti(this.seconds);

  final double seconds;

  static const _colors = [
    AppColors.spark,
    AppColors.pink,
    AppColors.peach,
    AppColors.lime,
    AppColors.lavender,
    AppColors.surfaceWhite,
  ];

  /// Where each piece starts and how fast it falls; the same every time.
  static final _pieces = () {
    final random = math.Random(7);
    return [
      for (var i = 0; i < 70; i++)
        (
          x: random.nextDouble(),
          y: random.nextDouble(),
          speed: 0.12 + random.nextDouble() * 0.16,
          turn: random.nextDouble() * 6,
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide * 0.022;
    for (final (i, piece) in _pieces.indexed) {
      final y = (piece.y + seconds * piece.speed) % 1.0;
      final sway = math.sin(seconds * 2 + piece.turn) * 0.015;
      canvas
        ..save()
        ..translate((piece.x + sway) * size.width, y * size.height)
        ..rotate(piece.turn + seconds * 1.5)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: side * (i.isEven ? 2 : 1),
              height: side,
            ),
            Radius.circular(side / 2),
          ),
          Paint()..color = _colors[i % _colors.length],
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_FallingConfetti old) => old.seconds != seconds;
}
