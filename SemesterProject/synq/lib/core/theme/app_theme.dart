import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Builds light and dark [ThemeData] for SYNQ (Material 3).
///
/// Both methods accept optional [primary] and [secondary] accent colors so
/// that [ThemeSettings] can produce a fresh [ThemeData] whenever the user
/// changes their color preferences. The SYNQ brand defaults are used when
/// no overrides are supplied.
abstract final class AppTheme {
  static ThemeData light({
    Color primary = AppColors.goldenGlow,
    Color secondary = AppColors.chocolate,
  }) =>
      ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme(
          brightness: Brightness.light,
          primary: primary,
          onPrimary: AppColors.graphite,
          secondary: secondary,
          onSecondary: AppColors.platinum,
          surface: AppColors.platinum,
          onSurface: AppColors.graphite,
          error: Colors.red,
          onError: AppColors.platinum,
        ),
        scaffoldBackgroundColor: AppColors.platinum,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.graphite,
          foregroundColor: AppColors.platinum,
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primary,
            foregroundColor: AppColors.graphite,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
          ),
        ),
        textTheme: const TextTheme(
          displayLarge: TextStyle(
            color: AppColors.graphite,
            fontWeight: FontWeight.bold,
          ),
          bodyMedium: TextStyle(color: AppColors.graphite),
        ),
      );

  static ThemeData dark({
    Color primary = AppColors.goldenGlow,
    Color secondary = AppColors.chocolate,
  }) =>
      ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme(
          brightness: Brightness.dark,
          primary: primary,
          onPrimary: AppColors.graphite,
          secondary: secondary,
          onSecondary: AppColors.platinum,
          surface: AppColors.graphite,
          onSurface: AppColors.platinum,
          error: Colors.redAccent,
          onError: AppColors.graphite,
        ),
        scaffoldBackgroundColor: AppColors.graphite,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1E1A1B), // darker than graphite
          foregroundColor: AppColors.platinum,
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primary,
            foregroundColor: AppColors.graphite,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
          ),
        ),
        textTheme: const TextTheme(
          displayLarge: TextStyle(
            color: AppColors.platinum,
            fontWeight: FontWeight.bold,
          ),
          bodyMedium: TextStyle(color: AppColors.platinum),
        ),
      );
}
