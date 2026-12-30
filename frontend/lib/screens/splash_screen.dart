import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/intro_store.dart';
import '../theme/app_colors.dart';
import '../widgets/mascot.dart';
import '../widgets/poster.dart';
import 'onboarding_screen.dart';

/// Opening screen: name, tagline and the mascot peeking in. Then [next]
/// replaces it, after the introduction on a new device.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.next});

  /// How long the opening screen stays up.
  static const Duration duration = Duration(seconds: 2);

  final Widget next;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late final Timer _timer;
  final Future<bool> _introDue = IntroStore().isDue();

  @override
  void initState() {
    super.initState();
    _timer = Timer(SplashScreen.duration, _showNext);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _showNext() async {
    final intro = await _introDue;
    if (!mounted) return;
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (context) =>
              intro ? OnboardingScreen(next: widget.next) : widget.next,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.primary,
        body: Stack(
          fit: StackFit.expand,
          alignment: Alignment.center,
          children: [
            const PosterBackground(),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 110),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Wordmark(fontSize: 52, badge: true),
                  SizedBox(height: 26),
                  Text(
                    'Screening & Progress Monitoring Tool',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppColors.surfaceWhite,
                    ),
                  ),
                ],
              ),
            ),
            // Peeks over the bottom edge.
            Positioned(
              bottom: -70,
              child: Mascot(
                size: MediaQuery.sizeOf(context).shortestSide * 0.7,
                mood: MascotMood.excited,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
