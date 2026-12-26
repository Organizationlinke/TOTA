import 'package:flutter/material.dart';

const navy = Color(0xFF14204A);
const navyRaised = Color(0xFF22316A);
const brand = Color(0xFF2446B8);
const brandSoft = Color(0xFFE6EBF9);
const ink = Color(0xFF17203A);
const muted = Color(0xFF5C6680);
const line = Color(0xFFDCE1EC);
const lineStrong = Color(0xFFB3BCD0);
const surface = Color(0xFFF3F5FA);
const headerFill = Color(0xFFF8F9FC);
const positive = Color(0xFF14734A);
const warning = Color(0xFF8F5B00);
const danger = Color(0xFFB4232C);

const medium = FontWeight.w500;
const strong = FontWeight.w600;

const _family = 'IBMPlexSansArabic';
const _figures = [FontFeature.tabularFigures()];

TextStyle type(double size, {FontWeight weight = FontWeight.w400, Color color = ink, double? height}) =>
    TextStyle(
      fontFamily: _family,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      fontFeatures: _figures,
    );

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: brand).copyWith(
    primary: brand,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: muted,
    outline: lineStrong,
    outlineVariant: line,
    error: danger,
    secondaryContainer: brandSoft,
    onSecondaryContainer: brand,
  );
  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: _family,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
  );
  final button = RoundedRectangleBorder(borderRadius: BorderRadius.circular(6));
  final dialog = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));

  OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(6),
    borderSide: BorderSide(color: color, width: width),
  );

  return base.copyWith(
    scaffoldBackgroundColor: surface,
    hoverColor: brand.withValues(alpha: 0.05),
    dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: ink,
      centerTitle: false,
      shape: const Border(bottom: BorderSide(color: line)),
      titleTextStyle: type(19, weight: strong),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      labelStyle: type(15, color: muted),
      helperStyle: type(13, color: muted),
      suffixStyle: type(14, color: muted),
      border: field(lineStrong),
      enabledBorder: field(lineStrong),
      focusedBorder: field(brand, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: button,
        textStyle: type(15, weight: strong),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: button,
        backgroundColor: Colors.white,
        foregroundColor: ink,
        side: const BorderSide(color: lineStrong),
        textStyle: type(15, weight: medium),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: button,
        textStyle: type(14.5, weight: strong),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelStyle: type(15, weight: strong, color: brand),
      unselectedLabelStyle: type(15, weight: medium, color: muted),
      labelColor: brand,
      unselectedLabelColor: muted,
      indicatorColor: brand,
      dividerColor: line,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: dialog,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: dialog,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(4)),
      textStyle: type(13, color: Colors.white),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: navy,
      contentTextStyle: type(14.5, color: Colors.white),
    ),
  );
}
