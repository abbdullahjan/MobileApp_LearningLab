import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_settings.dart';
import 'features/splash/splash_screen.dart';

void main() {
  runApp(const SynqApp());
}

class SynqApp extends StatefulWidget {
  const SynqApp({super.key});

  @override
  State<SynqApp> createState() => _SynqAppState();
}

class _SynqAppState extends State<SynqApp> {
  // Single source of truth for theme mode and accent colors.
  final ThemeSettings _themeSettings = ThemeSettings();

  @override
  void dispose() {
    _themeSettings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeSettings,
      builder: (context, _) {
        return MaterialApp(
          title: 'SYNQ',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(
            primary: _themeSettings.primaryColor,
            secondary: _themeSettings.secondaryColor,
          ),
          darkTheme: AppTheme.dark(
            primary: _themeSettings.primaryColor,
            secondary: _themeSettings.secondaryColor,
          ),
          themeMode: _themeSettings.themeMode,
          home: SplashScreen(themeSettings: _themeSettings),
        );
      },
    );
  }
}
