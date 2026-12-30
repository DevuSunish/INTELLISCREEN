import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

enum MascotMood { happy, excited, curious, calm }

/// The orange cloud. Drawn in code, so it needs no image files, and hidden
/// from screen readers because it is only decoration.
class Mascot extends StatelessWidget {
  const Mascot({super.key, this.size = 96, this.mood = MascotMood.happy});

  /// Width; the height is 0.8 of it.
  final double size;
  final MascotMood mood;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size(size, size * 0.8),
      painter: _MascotPainter(mood),
    ),
  );
}

class _MascotPainter extends CustomPainter {
  const _MascotPainter(this.mood);

  final MascotMood mood;

  // Drawn on a 100 x 80 grid: centre x, centre y, radius.
  static const _puffs = [
    (24.0, 50.0, 20.0),
    (36.0, 28.0, 20.0),
    (60.0, 24.0, 21.0),
    (77.0, 46.0, 20.0),
    (62.0, 58.0, 19.0),
    (40.0, 59.0, 19.0),
    (50.0, 42.0, 24.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final ink = Paint()..color = AppColors.border;
    final fill = Paint()..color = AppColors.mascot;
    final white = Paint()..color = AppColors.surfaceWhite;
    final line = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    // Ink discs behind slightly smaller orange ones leave one clean outline.
    for (final (x, y, r) in _puffs) {
      canvas.drawCircle(Offset(x, y), r, ink);
    }
    for (final (x, y, r) in _puffs) {
      canvas.drawCircle(Offset(x, y), r - 2, fill);
    }

    final look = switch (mood) {
      MascotMood.curious => const Offset(2.4, -2.4),
      MascotMood.excited => const Offset(0, -1.5),
      _ => const Offset(1, 1),
    };
    for (final x in const [39.0, 61.0]) {
      final eye = Offset(x, 38);
      if (mood == MascotMood.calm) {
        canvas.drawArc(
          Rect.fromCenter(center: eye, width: 14, height: 10),
          0.2,
          math.pi - 0.4,
          false,
          line,
        );
        continue;
      }
      final rect = Rect.fromCenter(center: eye, width: 16, height: 19);
      canvas
        ..drawOval(rect, white)
        ..drawOval(rect, line..strokeWidth = 1.8)
        ..drawCircle(eye + look, 4.6, ink)
        ..drawCircle(eye + look + const Offset(1.6, -1.8), 1.5, white);
    }
    line.strokeWidth = 2.4;

    if (mood == MascotMood.curious) {
      canvas
        ..drawLine(const Offset(32, 24), const Offset(44, 25), line)
        ..drawLine(const Offset(55, 21), const Offset(67, 18), line);
    }
    final mouth = Rect.fromCenter(
      center: const Offset(50, 53),
      width: 16,
      height: mood == MascotMood.excited ? 16 : 10,
    );
    if (mood == MascotMood.excited) {
      canvas.drawArc(mouth, 0, math.pi, true, ink);
    } else {
      canvas.drawArc(mouth, 0.3, math.pi - 0.6, false, line);
    }
  }

  @override
  bool shouldRepaint(_MascotPainter old) => old.mood != mood;
}

/// Short hand-drawn rays, set beside a title.
class SparkRays extends StatelessWidget {
  const SparkRays({super.key, this.size = 26, this.color = AppColors.spark});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _RaysPainter(color)),
  );
}

class _RaysPainter extends CustomPainter {
  const _RaysPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.width * 0.14
      ..strokeCap = StrokeCap.round;
    final corner = Offset(size.width * 0.05, size.height * 0.95);
    for (final degrees in const [-80.0, -45.0, -10.0]) {
      final angle = degrees * math.pi / 180;
      final way = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        corner + way * size.width * 0.4,
        corner + way * size.width * 0.85,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RaysPainter old) => old.color != color;
}

/// A hand-drawn arrow curving down to the right.
class DoodleArrow extends StatelessWidget {
  const DoodleArrow({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const _ArrowPainter()),
  );
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    final path = Path()
      ..moveTo(6, 6)
      ..cubicTo(36, 4, 40, 20, 34, 40)
      ..moveTo(25, 32)
      ..lineTo(34, 41)
      ..lineTo(43, 32);
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => false;
}

/// The app's name with its rays, on the splash, intro and sign-in screens.
class Wordmark extends StatelessWidget {
  const Wordmark({
    super.key,
    this.fontSize = 24,
    this.color = AppColors.surfaceWhite,
    this.rays = AppColors.spark,
  });

  final double fontSize;
  final Color color;
  final Color rays;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'INTELLISCREEN',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w900,
            letterSpacing: 0,
            color: color,
          ),
        ),
        SparkRays(size: fontSize * 0.8, color: rays),
      ],
    ),
  );
}
