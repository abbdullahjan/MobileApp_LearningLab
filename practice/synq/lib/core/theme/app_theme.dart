import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Builds light and dark [ThemeData] for SYNQ (Material 3).
///
/// Both methods accept optional [primary] and [secondary] accent colors so
/// that [ThemeSettings] can produce a fresh [ThemeData] whenever the user
/// changes their color preferences. The SYNQ brand defaults are used when
/// no overrides are supplied.
abstract final class AppTheme {
  /// Keeps accent controls legible against each theme's surface.
  static Color accessibleAccent(Color color, Brightness brightness) {
    final surface = brightness == Brightness.light
        ? AppColors.platinum
        : AppColors.graphite;
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
    }

    if (contrast(color, surface) >= 4.5) return color;
    final target = brightness == Brightness.light ? Colors.black : Colors.white;
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 20; i++) {
      final mid = (low + high) / 2;
      if (contrast(Color.lerp(color, target, mid)!, surface) >= 4.5) {
        high = mid;
      } else {
        low = mid;
      }
    }
    return Color.lerp(color, target, high)!;
  }

  static Color _onAccent(Color color) =>
      color.computeLuminance() > 0.179 ? Colors.black : Colors.white;
  static ThemeData light({
    Color primary = AppColors.goldenGlow,
    Color secondary = AppColors.chocolate,
  }) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme(
      brightness: Brightness.light,
      primary: primary,
      onPrimary: _onAccent(primary),
      secondary: secondary,
      onSecondary: _onAccent(secondary),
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
        foregroundColor: _onAccent(primary),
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
  }) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme(
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: _onAccent(primary),
      secondary: secondary,
      onSecondary: _onAccent(secondary),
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
        foregroundColor: _onAccent(primary),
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
