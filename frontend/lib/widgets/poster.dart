import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Giant condensed capitals, each line as wide as the page. The [punchline]
/// is dark, the lines before it are white. For blue pages without tasks only:
/// text a child reads stays in the app's main font.
class PosterHeadline extends StatelessWidget {
  const PosterHeadline(this.lines, {super.key, required this.punchline});

  final List<String> lines;
  final String punchline;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label: '${lines.join(' ')} $punchline',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in lines) _line(line, AppColors.surfaceWhite),
        _line(punchline, AppColors.navy),
      ],
    ),
  );

  Widget _line(String text, Color color) => FittedBox(
    fit: BoxFit.fitWidth,
    child: Text(
      text.toUpperCase(),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontFamily: AppFonts.poster,
        fontSize: 64,
        height: 1.12,
        letterSpacing: -0.6,
        fontWeight: FontWeight.w400,
        color: color,
      ),
    ),
  );
}

/// Wavy bands and confetti behind the opening screen.
class PosterBackground extends StatelessWidget {
  const PosterBackground({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: CustomPaint(size: Size.infinite, painter: _WavesPainter()),
  );
}

class _WavesPainter extends CustomPainter {
  const _WavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    void wave(double top, double height, Color color) {
      final path = Path()..moveTo(0, size.height * top);
      for (var i = 0; i <= 40; i++) {
        final x = i / 40;
        path.lineTo(
          size.width * x,
          size.height * top + math.sin(x * math.pi * 2.4 + top * 9) * height,
        );
      }
      path
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    wave(0.70, 22, AppColors.surfaceSky.withValues(alpha: 0.35));
    wave(0.79, 18, AppColors.surfaceSky);
    wave(0.88, 14, AppColors.surfaceSoft);

    // Fixed places, so the confetti stays clear of the name in the middle.
    const confetti = [
      (0.12, 0.10, AppColors.spark),
      (0.34, 0.16, AppColors.pink),
      (0.62, 0.08, AppColors.peach),
      (0.86, 0.15, AppColors.lime),
      (0.07, 0.27, AppColors.surfaceSky),
      (0.93, 0.29, AppColors.pink),
      (0.10, 0.60, AppColors.peach),
      (0.90, 0.61, AppColors.spark),
    ];
    final side = size.shortestSide * 0.028;
    for (final (i, (x, y, color)) in confetti.indexed) {
      final paint = Paint()..color = color;
      final center = Offset(size.width * x, size.height * y);
      if (i.isEven) {
        canvas.drawCircle(center, side * 0.7, paint);
        continue;
      }
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate(0.6 + i)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: side * 2,
              height: side * 0.9,
            ),
            Radius.circular(side * 0.45),
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_WavesPainter old) => false;
}
