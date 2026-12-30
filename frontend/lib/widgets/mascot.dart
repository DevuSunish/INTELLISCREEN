import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

enum MascotMood { happy, excited, curious, calm }

/// What it does with its hands.
enum MascotAct {
  rest,
  wave,
  read,
  write,
  speak,
  drink,
  play,
  draw,
  think;

  /// The one that suits a module of the screening.
  static MascotAct ofModule(String? key) => switch (key) {
    'handwriting' => write,
    'reading' => read,
    'phonological' => speak,
    'ran' => play,
    'memory' => think,
    _ => rest,
  };
}

/// The orange cloud. Drawn in code, so it needs no image files, and hidden
/// from screen readers because it is only decoration. It looks around and
/// blinks, unless the phone is set to reduce animations.
class Mascot extends StatefulWidget {
  const Mascot({
    super.key,
    this.size = 96,
    this.mood = MascotMood.happy,
    this.acts = const [MascotAct.rest],
    this.hands = true,
  });

  /// Width; the height is 0.88 of it, with room for what it holds.
  final double size;
  final MascotMood mood;

  /// Done one after the other, again and again, with a pause between them.
  /// Waving is done only once, as a greeting.
  final List<MascotAct> acts;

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
  late final _act = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
  );
  Timer? _timer;
  int _next = 0;

  /// Which of the acts is on, and the looks since it began.
  int _turn = 0;
  int _steps = 0;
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
    if (_doing != MascotAct.rest && _act.isDismissed) _act.forward();
    _timer = Timer.periodic(_pause, (_) => _step());
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _from = _to = _home;
  }

  MascotAct get _doing => widget.acts[_turn % widget.acts.length];

  /// Every third look the next act begins.
  void _nextAct() {
    if (++_steps % 3 != 0) return;
    final greeted = _doing == MascotAct.wave && widget.acts.length == 1;
    if (_doing == MascotAct.rest || greeted) return;
    _turn++;
    // The greeting is not repeated when the others have had their turn.
    if (_doing == MascotAct.wave) _turn++;
    _act.forward(from: 0);
  }

  /// How far the waving hand is up, 0 to 1. It waits until the page is open.
  double get _raised {
    if (_doing != MascotAct.wave) return 0;
    final t = _act.value;
    final up = math.min((t - 0.12) / 0.1, (1 - t) / 0.1).clamp(0.0, 1.0);
    return Curves.easeInOut.transform(up);
  }

  void _step() {
    _nextAct();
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
    _act.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_move, _act]),
        builder: (context, _) => CustomPaint(
          size: Size(widget.size, widget.size * 0.88),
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
            act: _doing,
            time: _act.value,
            raised: _raised,
            swing: math.sin(_act.value * math.pi * 10) * 0.5 * _raised,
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
    required this.act,
    required this.time,
    required this.raised,
    required this.swing,
  });

  /// How far the pupils are from the middle of the eyes.
  final Offset look;

  /// 1 for open eyes, 0 for shut ones.
  final double open;

  final bool hands;

  /// What it does, and how far it is with it, 0 to 1.
  final MascotAct act;
  final double time;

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
    if (hands && (act == MascotAct.rest || act == MascotAct.wave)) {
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
      final pupil = eye + (_gaze ?? look);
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
    if (act == MascotAct.speak || act == MascotAct.drink) {
      // Opens and closes to speak; a small round mouth for the straw.
      final talk = act == MascotAct.speak
          ? 4 + 8 * math.sin(time * math.pi * 9).abs()
          : 5.0;
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(50, 57),
          width: act == MascotAct.speak ? 11 : 5,
          height: talk,
        ),
        ink,
      );
    } else if (mood == MascotMood.excited) {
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
    if (hands) _props(canvas, line);
  }

  /// Where the eyes go while it is busy; null leaves them to look around.
  Offset? get _gaze => switch (act) {
    MascotAct.read => Offset(math.sin(time * math.pi * 6) * 3, 3.6),
    MascotAct.write || MascotAct.draw => Offset(_stroke * 3, 3.6),
    MascotAct.drink => const Offset(0, 3.4),
    MascotAct.play => Offset(3.4, 3 - _ball * 6.5),
    MascotAct.think => const Offset(3, -3.4),
    _ => null,
  };

  /// The pencil from side to side, -1 to 1.
  double get _stroke => math.sin(time * math.pi * 8);

  /// The ball's height, 0 in the hand and 1 at the top; four throws.
  double get _ball => math.sin(time * math.pi * 4).abs();

  void _props(Canvas canvas, Paint line) {
    final paper = Paint()..color = AppColors.surfaceWhite;
    Paint ink(double width) => Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void shape(Path path, Color color) => canvas
      ..drawPath(path, Paint()..color = color)
      ..drawPath(path, ink(1.8));

    /// A pencil or crayon in the right hand, with its tip at [tip].
    void pencil(Offset tip, Color color) {
      canvas
        ..save()
        ..translate(tip.dx, tip.dy)
        ..rotate(0.6);
      shape(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-2.6, -5)
          ..lineTo(-2.6, -31)
          ..lineTo(2.6, -31)
          ..lineTo(2.6, -5)
          ..close(),
        color,
      );
      canvas.restore();
      _hand(canvas, line, tip + const Offset(12, -13), -0.7, 1, scale: 0.72);
    }

    final sheet = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(27, 62, 46, 20),
          const Radius.circular(2),
        ),
      );
    switch (act) {
      case MascotAct.rest || MascotAct.wave:
        break;

      case MascotAct.read:
        for (final side in const [-1.0, 1.0]) {
          shape(
            Path()
              ..moveTo(50, 65)
              ..quadraticBezierTo(50 + side * 11, 59, 50 + side * 23, 63)
              ..lineTo(50 + side * 23, 81)
              ..quadraticBezierTo(50 + side * 11, 77, 50, 83)
              ..close(),
            AppColors.surfaceWhite,
          );
          for (final y in const [67.0, 71.0, 75.0]) {
            canvas.drawLine(
              Offset(50 + side * 5, y),
              Offset(50 + side * 18, y - 1.5),
              ink(1.1)..color = AppColors.primary,
            );
          }
        }
        // One page turns from right to left, halfway through.
        final turn = ((time - 0.45) / 0.2).clamp(0.0, 1.0);
        if (turn > 0 && turn < 1) {
          final x = math.cos(turn * math.pi) * 23;
          final lift = math.sin(turn * math.pi) * 9;
          shape(
            Path()
              ..moveTo(50, 65)
              ..quadraticBezierTo(50 + x / 2, 60 - lift, 50 + x, 63 - lift)
              ..lineTo(50 + x, 81 - lift)
              ..quadraticBezierTo(50 + x / 2, 78 - lift, 50, 83)
              ..close(),
            AppColors.cream,
          );
        }
        _hand(canvas, line, const Offset(25, 73), 0.2, -1);
        _hand(canvas, line, const Offset(75, 73), -0.2, 1);

      case MascotAct.write:
        shape(sheet, AppColors.surfaceWhite);
        // Two lines of handwriting that grow behind the pencil.
        final done = time == 0 ? 1.0 : time;
        var tip = const Offset(33, 70);
        for (final (row, y) in const [(0, 69.0), (1, 76.0)]) {
          final part = (done * 2 - row).clamp(0.0, 1.0);
          if (part == 0) continue;
          final words = Path()..moveTo(32, y);
          for (var x = 0.0; x <= 34 * part; x += 0.5) {
            tip = Offset(32 + x, y + math.sin(x * 1.5) * 1.6);
            words.lineTo(tip.dx, tip.dy);
          }
          canvas.drawPath(words, ink(1.3)..color = AppColors.primary);
        }
        _hand(canvas, line, const Offset(23, 73), 0.5, -1, scale: 0.8);
        pencil(tip, AppColors.lime);

      case MascotAct.draw:
        shape(sheet, AppColors.surfaceWhite);
        // A rainbow, one colour after the other.
        const colors = [
          AppColors.pink,
          AppColors.lime,
          AppColors.primary,
          AppColors.primaryBtn,
        ];
        final done = (time == 0 ? 1.0 : time) * colors.length;
        var tip = const Offset(50, 72);
        var color = colors.last;
        for (final (i, c) in colors.indexed) {
          final part = (done - i).clamp(0.0, 1.0);
          if (part == 0) continue;
          final arc = Rect.fromCircle(
            center: const Offset(50, 80),
            radius: 15.5 - i * 3,
          );
          canvas.drawArc(
            arc,
            math.pi,
            math.pi * part,
            false,
            ink(2.8)
              ..color = c
              ..strokeCap = StrokeCap.butt,
          );
          tip =
              arc.center +
              Offset.fromDirection(math.pi * (1 + part), arc.width / 2);
          color = c;
        }
        _hand(canvas, line, const Offset(23, 73), 0.5, -1, scale: 0.8);
        pencil(tip, color);

      case MascotAct.speak:
        // A speech bubble whose lines appear one after the other.
        shape(
          Path()
            ..addRRect(
              RRect.fromRectAndRadius(
                const Rect.fromLTWH(80, 0, 28, 19),
                const Radius.circular(7),
              ),
            )
            ..moveTo(84, 18)
            ..lineTo(80, 26)
            ..lineTo(91, 19),
          AppColors.surfaceWhite,
        );
        canvas.drawRect(const Rect.fromLTWH(84.5, 16, 6, 2.6), paper);
        for (final (i, x) in const [87.0, 94.0, 101.0].indexed) {
          final up = math.max(0, math.sin(time * math.pi * 9 - i * 0.9));
          canvas.drawCircle(
            Offset(x, 9.5 - up * 2.5),
            2.1,
            Paint()..color = AppColors.primaryBtn,
          );
        }
        final talk = math.sin(time * math.pi * 5) * 5;
        _hand(canvas, line, Offset(14, 62 - talk), 0.5, -1);
        _hand(canvas, line, Offset(87, 62 + talk), -0.5, 1);

      case MascotAct.drink:
        // The glass is full at rest and empties while it drinks.
        final level = 65 + 13 * time.clamp(0.0, 0.95);
        Path glass(double top) {
          final slope = (top - 62) / 20 * 2.5;
          return Path()
            ..moveTo(37 + slope, top)
            ..lineTo(63 - slope, top)
            ..lineTo(60.5, 84)
            ..lineTo(39.5, 84)
            ..close();
        }

        canvas
          ..drawPath(glass(62), Paint()..color = const Color(0xFFDCE8FF))
          ..drawPath(
            glass(time == 1 ? 65 : level),
            Paint()..color = AppColors.surfaceWhite,
          )
          ..drawLine(const Offset(53, 78), const Offset(50, 57), ink(4))
          ..drawLine(
            const Offset(53, 78),
            const Offset(50, 57),
            ink(2)..color = AppColors.pink,
          )
          ..drawPath(glass(62), ink(1.8));
        _hand(canvas, line, const Offset(33, 75), 0.35, -1, scale: 0.75);
        _hand(canvas, line, const Offset(67, 75), -0.35, 1, scale: 0.75);

      case MascotAct.play:
        final centre = Offset(94, 52 - _ball * 40);
        final ball = Rect.fromCircle(center: centre, radius: 9);
        canvas
          ..save()
          ..translate(centre.dx, centre.dy)
          ..rotate(time * math.pi * 6)
          ..translate(-centre.dx, -centre.dy);
        for (final (i, color) in const [
          AppColors.primary,
          AppColors.surfaceWhite,
          AppColors.pink,
          AppColors.primary,
          AppColors.surfaceWhite,
          AppColors.pink,
        ].indexed) {
          canvas.drawArc(
            ball,
            i * math.pi / 3,
            math.pi / 3,
            true,
            Paint()..color = color,
          );
        }
        canvas
          ..drawOval(ball, ink(1.8))
          ..restore();
        _hand(canvas, line, const Offset(13, 67), 0.5, -1);
        // The hand gives a little at each catch.
        _hand(canvas, line, Offset(92, 69 - _ball * 3), 1.3, 1);

      case MascotAct.think:
        // Numbers it tries to remember, one after the other.
        for (final (x, y, r) in const [(82.0, 21.0, 2.2), (87.0, 15.0, 3.2)]) {
          canvas
            ..drawCircle(Offset(x, y), r, paper)
            ..drawCircle(Offset(x, y), r, ink(1.6));
        }
        shape(
          Path()..addOval(const Rect.fromLTWH(85, -9, 25, 21)),
          AppColors.surfaceWhite,
        );
        final digits = const ['3', '7', '1', '5'];
        final number = TextPainter(
          text: TextSpan(
            text: digits[(time * 4).floor() % 4],
            style: const TextStyle(
              fontFamily: AppFonts.main,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryBtn,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        number.paint(
          canvas,
          Offset(97.5 - number.width / 2, 1.5 - number.height / 2),
        );
        number.dispose();
        _hand(canvas, line, const Offset(13, 67), 0.5, -1);
        // Taps its chin.
        _hand(
          canvas,
          line,
          Offset(62, 69 - math.sin(time * math.pi * 8).abs() * 2.5),
          -0.9,
          1,
        );
    }
  }

  /// A mitten with its thumb on the inner side. [side] is -1 for the left.
  void _hand(
    Canvas canvas,
    Paint line,
    Offset at,
    double angle,
    int side, {
    double scale = 1,
  }) {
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
      ..scale(scale)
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
      old.act != act ||
      old.time != time ||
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
