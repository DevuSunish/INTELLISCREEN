import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The look of every button, card, field and bar, following the theme brief:
/// pill buttons, soft shadows instead of borders, rounded cards and Lexend with
/// open letter spacing. Change it here, not in the screens.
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
  OutlineInputBorder input(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  RoundedRectangleBorder rounded(double radius) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));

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
      backgroundColor: AppColors.surfaceSoft,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: style(20, FontWeight.w700),
      iconTheme: const IconThemeData(color: AppColors.navy),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surfaceWhite,
      surfaceTintColor: Colors.transparent,
      shadowColor: AppColors.shadow,
      elevation: 4,
      shape: rounded(24),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primaryBtn,
        foregroundColor: AppColors.surfaceWhite,
        elevation: 0,
        minimumSize: const Size(64, 52),
        shape: pill,
        textStyle: button,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primaryBtn,
        minimumSize: const Size(64, 52),
        shape: pill,
        textStyle: button,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navy,
        backgroundColor: AppColors.surfaceWhite,
        side: const BorderSide(color: AppColors.surfaceSky, width: 1.5),
        minimumSize: const Size(64, 52),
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
      backgroundColor: AppColors.navy,
      foregroundColor: AppColors.surfaceWhite,
      shape: pill,
      extendedTextStyle: button,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceWhite,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: input(AppColors.border),
      enabledBorder: input(AppColors.border),
      focusedBorder: input(AppColors.primaryBtn, 2),
      hintStyle: const TextStyle(color: AppColors.textHint),
      labelStyle: const TextStyle(color: AppColors.textMuted),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surfaceWhite,
      shape: rounded(28),
      titleTextStyle: style(20, FontWeight.w700),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surfaceWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.navy,
      behavior: SnackBarBehavior.floating,
      shape: rounded(16),
    ),
    checkboxTheme: CheckboxThemeData(shape: rounded(6)),
    chipTheme: ChipThemeData(shape: pill),
  );
}
