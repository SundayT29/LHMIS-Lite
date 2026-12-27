import 'package:flutter/material.dart';

/// The website's colours: The LightHOUSE red on a warm neutral (stone) base.
abstract final class Brand {
  static const primary = Color(0xFF9B2015);
  static const primaryDark = Color(0xFF7C1A11);
  static const primaryLight = Color(0xFFF8ECE9);
  static const stone50 = Color(0xFFFAFAF9);
  static const stone200 = Color(0xFFE7E5E4);
  static const stone300 = Color(0xFFD6D3D1);
  static const stone500 = Color(0xFF78716C);
  static const stone700 = Color(0xFF44403C);
  static const stone900 = Color(0xFF1C1917);
  static const green = Color(0xFF047857);
  static const greenLight = Color(0xFFECFDF5);
  static const amber = Color(0xFFB45309);
  static const amberLight = Color(0xFFFFFBEB);
  static const red = Color(0xFFB91C1C);
  static const redLight = Color(0xFFFEF2F2);
  static const blue = Color(0xFF1D4ED8);
  static const blueLight = Color(0xFFEFF6FF);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.primary,
    primary: Brand.primary,
    onPrimary: Colors.white,
    surface: Colors.white,
    error: Brand.red,
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: Brand.stone300),
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Brand.stone50,
    appBarTheme: const AppBarTheme(
      backgroundColor: Brand.primary,
      foregroundColor: Colors.white,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: const BorderSide(color: Brand.primary, width: 2)),
      errorBorder: border.copyWith(borderSide: const BorderSide(color: Brand.red)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        foregroundColor: Brand.stone900,
        side: const BorderSide(color: Brand.stone300),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
