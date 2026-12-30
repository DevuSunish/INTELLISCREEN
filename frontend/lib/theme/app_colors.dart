import 'package:flutter/material.dart';

/// Every colour and font in the app. Change the look here.
///
/// Playful editorial look: pastel pages, ink outlines, violet buttons and an
/// orange mascot. Text on every colour below is readable (WCAG AA).
abstract final class AppColors {
  // Pages
  static const surfaceSoft = Color(0xFFE6F6EA); // mint, most pages
  static const pageLilac = Color(0xFFEAE2F8);
  static const cream = Color(0xFFF7F4EA);
  static const surfaceWhite = Color(0xFFFFFFFF);

  // Brand
  static const primary = Color(0xFF4F67DC); // blue hero surfaces
  static const primaryBtn = Color(0xFF6C47D9); // violet, white labels
  static const lime = Color(0xFF9CC63B); // button on blue, ink label
  static const spark = Color(0xFFD3EA8A); // highlighted words and spark cards
  static const mascot = Color(0xFFF47A1F); // decoration only
  static const olive = Color(0xFF9AA338); // ticked boxes

  // Card tints
  static const surfaceSky = Color(0xFFCBD5FB);
  static const bgPage = Color(0xFFEAE2F8);
  static const peach = Color(0xFFFFD9C2);
  static const pink = Color(0xFFFBD0E4);
  static const lavender = Color(0xFFD9CCF7);

  // Ink
  static const navy = Color(0xFF18181B); // text and icons on tints
  static const textHeading = Color(0xFF18181B);
  static const textOnSky = Color(0xFF18181B);
  static const textMuted = Color(0xFF52525B);
  static const textHint = Color(0xFF71717A); // placeholders only
  static const streakSub = Color(0xFF7A350B); // warnings on peach
  static const border = Color(0xFF18181B);
  static const danger = Color(0xFFB91C1C); // destructive actions only
}

abstract final class AppFonts {
  static const main = 'Lexend';
  static const poster = 'Anton'; // headlines of the opening and login pages
  static const wordmark = 'TitanOne'; // the app's name
  static const fallback = ['OpenDyslexic'];
}

/// Outlines, corners and the flat offset shadow of outlined cards.
abstract final class AppShapes {
  static const card = 18.0;
  static const line = 2.0;
  static const ink = BorderSide(color: AppColors.border, width: line);
  static const inkBorder = Border.fromBorderSide(ink);
  static const flatShadow = [
    BoxShadow(color: AppColors.border, offset: Offset(3, 4)),
  ];
}
