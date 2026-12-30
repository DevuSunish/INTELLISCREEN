import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

enum MascotMood { happy, excited, curious, calm }

/// The orange cloud. Drawn in code, so it needs no image files, and hidden
/// from screen readers because it is only decoration. It looks around and
/// blinks, unless the phone is set to reduce animations.
class Mascot extends StatefulWidget {
  const Mascot({
    super.key,
    this.size = 96,
    this.mood = MascotMood.happy,
    this.wave = false,
    this.hands = true,
  });

  /// Width; the height is 0.8 of it.
  final double size;
  final MascotMood mood;

  /// Lifts a hand and waves when it appears.
  final bool wave;

  /// False where the hands are drawn elsewhere, as when it claps.
  final bool hands;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with TickerProviderStateMixin {
  /// Where the eyes go next, one after the other; null is a blink.
  static const List<Offset?> _looks = [
    Offset(-3, 0.6),
    null,
    Offset(3, 0.6),
    Offset(0, -3.4),
    null,
  ];
  static const _pause = Duration(milliseconds: 1700);

  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
  );
  Timer? _timer;
  int _next = 0;
  bool _blink = false;
  late Offset _from = _home;
  late Offset _to = _home;

  Offset get _home => switch (widget.mood) {
    MascotMood.curious => const Offset(1.8, -2.4),
    MascotMood.excited => const Offset(0, -1.5),
    _ => const Offset(0.6, 0.8),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (widget.wave && _wave.isDismissed) _wave.forward();
    _timer = Timer.periodic(_pause, (_) => _step());
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _from = _to = _home;
  }

  /// How far the waving hand is up, 0 to 1. It waits until the page is open.
  double get _raised {
    final t = _wave.value;
    final up = math.min((t - 0.12) / 0.1, (1 - t) / 0.1).clamp(0.0, 1.0);
    return Curves.easeInOut.transform(up);
  }

  void _step() {
    // Closed eyes stay closed.
    if (widget.mood == MascotMood.calm) return;
    // After the last look the eyes return to where the mood has them.
    final look = _next == _looks.length ? _home : _looks[_next];
    _next = (_next + 1) % (_looks.length + 1);
    setState(() {
      _blink = look == null;
      _from = _to;
      _to = look ?? _to;
    });
    _move.forward(from: 0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _move.dispose();
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_move, _wave]),
        builder: (context, _) => CustomPaint(
          size: Size(widget.size, widget.size * 0.8),
          painter: _MascotPainter(
            widget.mood,
            look: Offset.lerp(
              _from,
              _to,
              Curves.easeInOut.transform(_move.value),
            )!,
            // Shut halfway through a blink, open at both ends.
            open: _blink ? (2 * _move.value - 1).abs() : 1,
            hands: widget.hands,
            raised: _raised,
            swing: math.sin(_wave.value * math.pi * 10) * 0.5 * _raised,
          ),
        ),
      ),
    ),
  );
}

class _MascotPainter extends CustomPainter {
  const _MascotPainter(
    this.mood, {
    required this.look,
    required this.open,
    required this.hands,
    required this.raised,
    required this.swing,
  });

  /// How far the pupils are from the middle of the eyes.
  final Offset look;

  /// 1 for open eyes, 0 for shut ones.
  final double open;

  final bool hands;

  /// The right hand: 0 at rest, 1 held up; [swing] tilts it to wave.
  final double raised;
  final double swing;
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
    // One soft light from the upper left over the whole figure, like clay.
    final fill = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.35, -0.65),
        radius: 0.95,
        colors: [Color(0xFFFFB066), AppColors.mascot, Color(0xFFD75F0C)],
        stops: [0, 0.5, 1],
      ).createShader(const Rect.fromLTWH(0, 0, 100, 80));
    final white = Paint()..color = AppColors.surfaceWhite;
    final line = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    // A small leaf on top, behind the head.
    final leaf = Paint()..color = AppColors.lime;
    for (final (angle, length) in const [(-0.75, 13.0), (0.6, 16.0)]) {
      final shape = Path()
        ..quadraticBezierTo(-length * 0.45, -length * 0.6, 0, -length)
        ..quadraticBezierTo(length * 0.45, -length * 0.6, 0, 0);
      canvas
        ..save()
        ..translate(53, 7)
        ..rotate(angle)
        ..drawPath(shape, leaf)
        ..drawPath(shape, line..strokeWidth = 1.8)
        ..restore();
    }

    // Ink discs behind slightly smaller orange ones leave one clean outline.
    for (final (x, y, r) in _puffs) {
      canvas.drawCircle(Offset(x, y), r, ink);
    }
    for (final (x, y, r) in _puffs) {
      canvas.drawCircle(Offset(x, y), r - 2, fill);
    }
    if (hands) {
      _hand(canvas, line, const Offset(13, 67), 0.5, -1);
      final at = Offset.lerp(
        const Offset(87, 65),
        const Offset(97, 22),
        raised,
      )!;
      _hand(
        canvas,
        line,
        at + Offset(swing * 7, 0),
        -0.5 + raised * 0.75 + swing,
        1,
      );
    }
    // Light catching the top of the head.
    canvas
      ..save()
      ..translate(30, 17)
      ..rotate(-0.65)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 15, height: 6),
        Paint()..color = const Color(0x73FFFFFF),
      )
      ..restore();

    final cheek = Paint()..color = const Color(0xB3FF7FA3);
    for (final x in const [24.0, 76.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 51), width: 13, height: 8),
        cheek,
      );
    }

    line.strokeWidth = 2.4;
    for (final x in const [37.0, 63.0]) {
      final eye = Offset(x, 39);
      // Closed: a gentle curve, also halfway through a blink.
      if (mood == MascotMood.calm || open < 0.15) {
        canvas.drawArc(
          Rect.fromCenter(center: eye, width: 15, height: 10),
          0.2,
          math.pi - 0.4,
          false,
          line,
        );
        continue;
      }
      final rect = Rect.fromCenter(center: eye, width: 21, height: 24 * open);
      final pupil = eye + look;
      canvas
        ..drawOval(rect, white)
        ..save()
        ..clipPath(Path()..addOval(rect))
        ..drawCircle(pupil, 7.2, ink)
        ..drawCircle(pupil + const Offset(2.4, -2.8), 2.5, white)
        ..drawCircle(pupil + const Offset(-2.4, 2.8), 1.3, white)
        ..restore();
    }

    // Short raised brows look surprised, not cross.
    if (mood == MascotMood.curious) {
      for (final x in const [36.0, 64.0]) {
        canvas.drawArc(
          Rect.fromCenter(center: Offset(x, 25), width: 11, height: 7),
          math.pi + 0.5,
          math.pi - 1,
          false,
          line,
        );
      }
    }
    if (mood == MascotMood.excited) {
      final mouth = Path()
        ..addArc(
          Rect.fromCenter(center: const Offset(50, 54), width: 17, height: 19),
          0,
          math.pi,
        )
        ..close();
      canvas
        ..drawPath(mouth, ink)
        ..save()
        ..clipPath(mouth)
        ..drawCircle(
          const Offset(50, 64),
          5.5,
          Paint()..color = const Color(0xFFFF7FA3),
        )
        ..restore();
    } else {
      canvas.drawArc(
        Rect.fromCenter(center: const Offset(50, 53), width: 13, height: 10),
        0.25,
        math.pi - 0.5,
        false,
        line,
      );
    }
  }

  /// A mitten with its thumb on the inner side. [side] is -1 for the left.
  void _hand(Canvas canvas, Paint line, Offset at, double angle, int side) {
    final fill = Paint()..color = const Color(0xFFFF9A45);
    line.strokeWidth = 2;
    final palm = Rect.fromCenter(center: Offset.zero, width: 15, height: 20);
    final thumb = Rect.fromCenter(
      center: Offset(-side * 7.5, 0.5),
      width: 8,
      height: 10,
    );
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(angle)
      ..drawOval(thumb, fill)
      ..drawOval(thumb, line)
      ..drawOval(palm, fill)
      ..drawOval(palm, line)
      ..restore();
  }

  @override
  bool shouldRepaint(_MascotPainter old) =>
      old.mood != mood ||
      old.look != look ||
      old.open != open ||
      old.hands != hands ||
      old.raised != raised ||
      old.swing != swing;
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

/// The app's name with its rays, on the splash, intro and sign-in screens.
class Wordmark extends StatelessWidget {
  const Wordmark({
    super.key,
    this.fontSize = 24,
    this.color = AppColors.surfaceWhite,
    this.rays = AppColors.spark,
    this.badge = false,
  });

  final double fontSize;
  final Color color;
  final Color rays;

  /// Tilted like a sticker, with an ink edge.
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final name = _name();
    return badge ? Transform.rotate(angle: -0.07, child: name) : name;
  }

  Widget _name() => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'INTELLISCREEN',
          style: TextStyle(
            fontSize: fontSize,
            fontFamily: AppFonts.wordmark,
            fontWeight: FontWeight.w400,
            letterSpacing: -0.2,
            color: color,
            shadows: [
              if (badge)
                for (final offset in const [
                  Offset(-2, 0),
                  Offset(0, -2),
                  Offset(2, 0),
                  Offset(0, 2),
                  Offset(3, 5),
                ])
                  Shadow(color: AppColors.border, offset: offset),
            ],
          ),
        ),
        SparkRays(size: fontSize * 0.8, color: rays),
      ],
    ),
  );
}
