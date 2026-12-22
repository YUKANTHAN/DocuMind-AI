import 'package:flutter/material.dart';

class AppTheme {
  static const Color darkBackground = Color(0xFF0C0C0E);
  static const Color darkRaised = Color(0xFF111114);
  static const Color darkOverlay = Color(0xFF16161a);
  static const Color darkHover = Color(0xFF1C1C21);
  static const Color accent = Color(0xFF7B68EE);
  static const Color textPrimary = Color(0xFFE2E2E8);
  static const Color textDim = Color(0xFF8888A0);
  static const Color textFaint = Color(0xFF44445A);
  static const Color borderColor = Color(0xFF1E1E26);
  static const Color error = Color(0xFFE5484D);
  static const Color success = Color(0xFF30A46C);

  static ThemeData dark() {
    return ThemeData.dark().copyWith(
      scaffoldBackgroundColor: darkBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: darkRaised,
        foregroundColor: textPrimary,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkOverlay,
        border: OutlineInputBorder(
          borderSide: BorderSide(color: borderColor),
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: borderColor),
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: accent, width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        hintStyle: const TextStyle(color: textFaint),
        labelStyle: const TextStyle(color: textPrimary),
      ),
      cardTheme: const CardTheme(
        color: darkRaised,
        elevation: 2,
        margin: EdgeInsets.all(8),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: darkRaised,
        selectedItemColor: accent,
        unselectedItemColor: textDim,
      ),
    );
  }

  static ThemeData light() {
    return ThemeData.light().copyWith(
      scaffoldBackgroundColor: Colors.white,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Color(0xFFF5F5F5),
        border: OutlineInputBorder(
          borderSide: BorderSide(color: Color(0xFFE0E0E0)),
        ),
        hintStyle: TextStyle(color: Color(0xFF999999)),
      ),
    );
  }
}