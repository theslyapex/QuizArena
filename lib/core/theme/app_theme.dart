// ignore: deprecated_member_use
import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const background = Color(0xFF0B1020);
  static const surface = Color(0xFF151D33);
  static const primary = Color(0xFF7868F7);
  static const accent = Color(0xFFFFC857);
  static const textPrimary = Color(0xFFF4F5FA);
  static const textMuted = Color(0xFF9AA4BC);

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      surface: surface,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme.copyWith(
        primary: primary,
        secondary: accent,
        surface: surface,
      ),
      scaffoldBackgroundColor: background,
      fontFamily: 'Vazirmatn',
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFF27314D)),
        ),
      ),
    );
  }
}
