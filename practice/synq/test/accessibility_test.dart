import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:synq/core/theme/app_colors.dart';
import 'package:synq/core/theme/app_theme.dart';
import 'package:synq/core/theme/theme_settings.dart';

void main() {
  test('preset accents meet 4.5 contrast against both surfaces', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
    }
    for (final pair in presetColors.values) {
      for (final color in [pair.$1, pair.$2]) {
        expect(contrast(AppTheme.accessibleAccent(color, Brightness.light), AppColors.platinum), greaterThanOrEqualTo(4.49));
        expect(contrast(AppTheme.accessibleAccent(color, Brightness.dark), AppColors.graphite), greaterThanOrEqualTo(4.49));
      }
    }
  });
  test('custom colors and text size survive switching presets', () {
    final settings = ThemeSettings();
    settings.setPrimaryColor(const Color(0xff123456));
    settings.setSecondaryColor(const Color(0xffabcdef));
    settings.setFontPreference(FontPreference.extraLarge);
    settings.setPreset(ColorPreset.protanopia);
    settings.setPreset(ColorPreset.custom);
    expect(settings.primaryColor, const Color(0xff123456));
    expect(settings.secondaryColor, const Color(0xffabcdef));
    expect(settings.fontPreference, FontPreference.extraLarge);
    settings.dispose();
  });
}
