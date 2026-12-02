import 'package:flutter/material.dart';

import '../constants/app_constants.dart';

/// Dark theme configuration optimized for the camera viewfinder and controls.
class AppTheme {
  AppTheme._();

  static const Color backgroundColor = Color(0xFF0A0A0C);
  static const Color surfaceColor = Color(0xFF16161B);
  static const Color cardColor = Color(0xFF1E1E26);
  static const Color accentColor = Color(0xFF00D2FF);
  static const Color recordColor = Color(0xFFFF3B30);
  static const Color stampAmber = Color(0xFFFFD54F);
  static const Color textPrimary = Color(0xFFF5F5F7);
  static const Color textSecondary = Color(0xFFA0A0AB);
  static const Color borderColor = Color(0xFF2C2C36);

  static ThemeData get darkTheme {
    const ColorScheme colorScheme = ColorScheme.dark(
      primary: accentColor,
      onPrimary: Colors.black,
      secondary: stampAmber,
      onSecondary: Colors.black,
      surface: surfaceColor,
      onSurface: textPrimary,
      error: recordColor,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: backgroundColor,
      cardColor: cardColor,
      dividerColor: borderColor,
      appBarTheme: const AppBarTheme(
        backgroundColor: backgroundColor,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentColor,
          foregroundColor: Colors.black,
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: cardColor,
        contentTextStyle: const TextStyle(color: textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: textPrimary,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
        titleLarge: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(
          color: textPrimary,
          fontSize: 15,
        ),
        bodyMedium: TextStyle(
          color: textSecondary,
          fontSize: 14,
        ),
      ),
    );
  }

  // ── Stamp overlay text styles ──

  static const TextStyle stampLocationTitle = TextStyle(
    fontFamily: AppConstants.stampFontFamily,
    fontFamilyFallback: <String>['monospace'],
    fontSize: 13,
    fontWeight: FontWeight.bold,
    color: Colors.white,
    height: 1.4,
  );

  static const TextStyle stampLocationSubtitle = TextStyle(
    fontFamily: AppConstants.stampFontFamily,
    fontFamilyFallback: <String>['monospace'],
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: Color(0xFFCCCCCC),
    height: 1.3,
  );

  static const TextStyle stampCoordinates = TextStyle(
    fontFamily: AppConstants.stampFontFamily,
    fontFamilyFallback: <String>['monospace'],
    fontSize: 10,
    fontWeight: FontWeight.w500,
    color: stampAmber,
    height: 1.3,
  );

  static const TextStyle stampDateTime = TextStyle(
    fontFamily: AppConstants.stampFontFamily,
    fontFamilyFallback: <String>['monospace'],
    fontSize: 10,
    fontWeight: FontWeight.w500,
    color: Color(0xFFBBBBBB),
    height: 1.3,
  );
}
