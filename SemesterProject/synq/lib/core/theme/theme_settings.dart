import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Holds the runtime theme configuration for SYNQ.
///
/// Listeners are notified whenever [themeMode], [primaryColor], or
/// [secondaryColor] changes. Pass an instance down the widget tree (or via
/// an InheritedWidget / provider) so that any future Settings screen can call
/// the setters without touching unrelated code.
class ThemeSettings extends ChangeNotifier {
  ThemeSettings({
    ThemeMode initialThemeMode = ThemeMode.light,
    Color initialPrimaryColor = AppColors.goldenGlow,
    Color initialSecondaryColor = AppColors.chocolate,
  })  : _themeMode = initialThemeMode,
        _primaryColor = initialPrimaryColor,
        _secondaryColor = initialSecondaryColor;

  // ── Fields ────────────────────────────────────────────────────────────────

  ThemeMode _themeMode;
  Color _primaryColor;
  Color _secondaryColor;

  // ── Getters ───────────────────────────────────────────────────────────────

  ThemeMode get themeMode => _themeMode;
  Color get primaryColor => _primaryColor;
  Color get secondaryColor => _secondaryColor;
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  // ── Setters ───────────────────────────────────────────────────────────────

  /// Switches between light and dark mode.
  void toggleThemeMode() {
    _themeMode =
        _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
  }

  /// Replaces the primary accent color (e.g. from a future Settings screen).
  void setPrimaryColor(Color color) {
    if (_primaryColor == color) return;
    _primaryColor = color;
    notifyListeners();
  }

  /// Replaces the secondary accent color (e.g. from a future Settings screen).
  void setSecondaryColor(Color color) {
    if (_secondaryColor == color) return;
    _secondaryColor = color;
    notifyListeners();
  }

  /// Resets both accent colors to the default SYNQ palette.
  void resetColors() {
    _primaryColor = AppColors.goldenGlow;
    _secondaryColor = AppColors.chocolate;
    notifyListeners();
  }
}
