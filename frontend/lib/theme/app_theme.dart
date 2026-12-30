import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

/// The look of every button, card, field and bar: pill buttons, ink outlines,
/// flat cards and Lexend with open letter spacing. Change it here, not in the
/// screens.
ThemeData buildAppTheme() {
  const spacing = 0.3;
  TextStyle style(double size, FontWeight weight, [double height = 1.4]) =>
      TextStyle(
        fontFamily: AppFonts.main,
        fontFamilyFallback: AppFonts.fallback,
        fontSize: size,
        fontWeight: weight,
        height: height,
        letterSpacing: spacing,
        color: AppColors.textHeading,
      );
  final button = style(16, FontWeight.w600, 1.3);
  const pill = StadiumBorder();
  OutlineInputBorder input(Color color, [double width = 1.5]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  RoundedRectangleBorder rounded(double radius) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: AppShapes.ink,
  );

  return ThemeData(
    useMaterial3: true,
    fontFamily: AppFonts.main,
    fontFamilyFallback: AppFonts.fallback,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primaryBtn,
      primary: AppColors.primaryBtn,
      secondary: AppColors.navy,
      surface: AppColors.surfaceWhite,
    ),
    scaffoldBackgroundColor: AppColors.surfaceSoft,
    textTheme: TextTheme(
      headlineSmall: style(24, FontWeight.w700),
      titleLarge: style(20, FontWeight.w700),
      titleMedium: style(16, FontWeight.w600),
      titleSmall: style(14, FontWeight.w600),
      bodyLarge: style(16, FontWeight.w400, 1.6),
      bodyMedium: style(14, FontWeight.w400, 1.5),
      bodySmall: style(14, FontWeight.w400),
      labelLarge: button,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      // Dark clock and battery icons on the pale pages.
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: style(20, FontWeight.w700),
      iconTheme: const IconThemeData(color: AppColors.navy),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surfaceWhite,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: rounded(AppShapes.card),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primaryBtn,
        foregroundColor: AppColors.surfaceWhite,
        elevation: 0,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: pill,
        textStyle: button,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primaryBtn,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: pill,
        textStyle: button,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navy,
        backgroundColor: AppColors.surfaceWhite,
        side: AppShapes.ink,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: pill,
        textStyle: button,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: pill,
        textStyle: button.copyWith(fontSize: 14),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.primaryBtn,
      foregroundColor: AppColors.surfaceWhite,
      elevation: 0,
      shape: const StadiumBorder(side: AppShapes.ink),
      extendedTextStyle: button,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceWhite,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: input(AppColors.border),
      enabledBorder: input(AppColors.border),
      focusedBorder: input(AppColors.primaryBtn, 2.5),
      hintStyle: const TextStyle(color: AppColors.textHint),
      labelStyle: const TextStyle(color: AppColors.textMuted),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surfaceWhite,
      shape: rounded(24),
      titleTextStyle: style(20, FontWeight.w700),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surfaceWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: AppShapes.ink,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.navy,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: AppShapes.ink,
    ),
    chipTheme: const ChipThemeData(
      shape: pill,
      side: BorderSide(color: AppColors.border, width: 1.5),
      backgroundColor: AppColors.surfaceWhite,
      selectedColor: AppColors.spark,
      checkmarkColor: AppColors.navy,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: AppColors.surfaceWhite,
        foregroundColor: AppColors.navy,
        selectedBackgroundColor: AppColors.spark,
        selectedForegroundColor: AppColors.navy,
        side: const BorderSide(color: AppColors.border, width: 1.5),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primaryBtn,
      linearTrackColor: AppColors.surfaceWhite,
    ),
  );
}
