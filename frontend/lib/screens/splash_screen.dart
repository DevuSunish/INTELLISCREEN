import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Opening screen: logo, name and tagline, then [next] replaces it.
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

  void _showNext() {
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (context) => widget.next));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.surfaceSky,
              AppColors.bgPage,
              AppColors.surfaceWhite,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  color: AppColors.surfaceSky,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surfaceSky, width: 2),
                ),
                child: const Icon(
                  Icons.auto_stories_rounded,
                  size: 60,
                  color: AppColors.primaryBtn,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'INTELLISCREEN',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  color: AppColors.textHeading,
                ),
              ),
              const SizedBox(height: 8),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  'Screening & Progress Monitoring Tool',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
