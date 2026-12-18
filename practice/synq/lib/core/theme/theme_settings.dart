import 'package:flutter/material.dart';

import 'app_colors.dart';

enum ColorPreset {
  synq,
  protanopia,
  deuteranopia,
  tritanopia,
  monochrome,
  highContrast,
  custom,
}

enum FontPreference { system, large, extraLarge }

const presetColors = <ColorPreset, (Color, Color)>{
  ColorPreset.synq: (Color(0xFFBDBF09), Color(0xFFD96C06)),
  ColorPreset.protanopia: (Color(0xFF0072B2), Color(0xFFE69F00)),
  ColorPreset.deuteranopia: (Color(0xFF005A9C), Color(0xFFE69F00)),
  ColorPreset.tritanopia: (Color(0xFFA63D73), Color(0xFF007F72)),
  ColorPreset.monochrome: (Color(0xFF505050), Color(0xFF777777)),
  ColorPreset.highContrast: (Colors.black, Colors.black),
};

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
  }) : _themeMode = initialThemeMode,
       _primaryColor = initialPrimaryColor,
       _secondaryColor = initialSecondaryColor;

  // ── Fields ────────────────────────────────────────────────────────────────

  ThemeMode _themeMode;
  Color _primaryColor;
  Color _secondaryColor;
  ColorPreset _preset = ColorPreset.synq;
  FontPreference _fontPreference = FontPreference.system;
  Color _customPrimary = AppColors.goldenGlow;
  Color _customSecondary = AppColors.chocolate;

  // ── Getters ───────────────────────────────────────────────────────────────

  ThemeMode get themeMode => _themeMode;
  Color get primaryColor => _primaryColor;
  Color get secondaryColor => _secondaryColor;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  ColorPreset get preset => _preset;
  FontPreference get fontPreference => _fontPreference;
  Color get customPrimary => _customPrimary;
  Color get customSecondary => _customSecondary;

  void restoreAccessibility({
    required ColorPreset preset,
    required FontPreference font,
    required Color customPrimary,
    required Color customSecondary,
  }) {
    _customPrimary = customPrimary;
    _customSecondary = customSecondary;
    _fontPreference = font;
    setPreset(preset);
  }

  void setPreset(ColorPreset preset) {
    _preset = preset;
    final colors = presetColors[preset] ?? (_customPrimary, _customSecondary);
    _primaryColor = colors.$1;
    _secondaryColor = colors.$2;
    notifyListeners();
  }

  void setFontPreference(FontPreference preference) {
    if (_fontPreference == preference) return;
    _fontPreference = preference;
    notifyListeners();
  }

  // ── Setters ───────────────────────────────────────────────────────────────

  /// Switches between light and dark mode.
  void toggleThemeMode() {
    _themeMode = _themeMode == ThemeMode.light
        ? ThemeMode.dark
        : ThemeMode.light;
    notifyListeners();
  }

  /// Sets the theme mode directly (used by the Settings screen).
  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  /// Replaces the primary accent color (e.g. from a future Settings screen).
  void setPrimaryColor(Color color) {
    if (_primaryColor == color && _preset == ColorPreset.custom) return;
    _primaryColor = color;
    _customPrimary = color;
    _customSecondary = _secondaryColor;
    _preset = ColorPreset.custom;
    notifyListeners();
  }

  /// Replaces the secondary accent color (e.g. from a future Settings screen).
  void setSecondaryColor(Color color) {
    if (_secondaryColor == color && _preset == ColorPreset.custom) return;
    _secondaryColor = color;
    _customSecondary = color;
    _customPrimary = _primaryColor;
    _preset = ColorPreset.custom;
    notifyListeners();
  }

  /// Resets both accent colors to the default SYNQ palette.
  void resetColors() {
    setPreset(ColorPreset.synq);
  }
}
