import 'package:flutter/material.dart';

/// Every colour and font in the app. Change the look here.
abstract final class AppColors {
  static const bgPage = Color(0xFFC4E6FF);
  static const surfaceSky = Color(0xFFACDDFE);
  static const surfaceWhite = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFF4FAFF);
  static const primary = Color(0xFF2293FD); // decoration and large text only
  static const primaryBtn = Color(0xFF0B6FD6); // white labels, AA
  static const navy = Color(0xFF221D72); // text on pastels
  static const peach = Color(0xFFFDDE9E);
  static const pink = Color(0xFFF9BAE4);
  static const lavender = Color(0xFFC7BBF9);
  static const textHeading = Color(0xFF121117);
  static const textOnSky = Color(0xFF052440);
  static const textMuted = Color(0xFF6A696E);
  static const textHint = Color(0xFFB4B4B4); // placeholders only
  static const streakSub = Color(0xFF796435);
  static const dolphin = Color(0xFF5FBDE5); // mascot
  static const border = Color(0xFFE6EAF0);
  static const danger = Color(0xFFB91C1C); // destructive actions only
  static const shadow = Color(0x2E2293FD);
}

abstract final class AppFonts {
  static const main = 'Lexend';
  static const fallback = ['OpenDyslexic'];
}
