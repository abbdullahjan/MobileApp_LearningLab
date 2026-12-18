import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/theme_settings.dart';
import 'features/splash/splash_screen.dart';
import 'core/store/database_service.dart';
import 'core/store/conversation_store.dart';
import 'core/store/shared_storage.dart';
import 'core/models/user_profile.dart';
import 'core/network/lan_service.dart';

void main() {
  runApp(const SynqApp());
}

class SynqApp extends StatefulWidget {
  const SynqApp({super.key});

  @override
  State<SynqApp> createState() => _SynqAppState();
}

class _SynqAppState extends State<SynqApp> with WidgetsBindingObserver {
  // Single source of truth for theme mode and accent colors.
  final ThemeSettings _themeSettings = ThemeSettings();
  late final Future<void> _initialization = _initialize();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    debugPrint('SYNQ lifecycle: ${state.name}');
    if (state == AppLifecycleState.resumed) {
      _initialization
          .then((_) {
            if (mounted) LanService.instance.resume();
          })
          .catchError((Object error) {
            debugPrint('SYNQ lifecycle: initialization unavailable: $error');
          });
    }
  }

  Future<void> _initialize() async {
    final service = await DatabaseService.open();
    DatabaseService.instance = service;
    final profile = await service.profile();
    UserProfile.displayName = profile['display_name'] as String? ?? '';
    final settings = await service.settings();
    _themeSettings.setThemeMode(
      ThemeMode.values.firstWhere(
        (mode) => mode.name == settings['theme_mode'],
        orElse: () => ThemeMode.light,
      ),
    );
    final primary = int.tryParse(settings['primary_color'] ?? '');
    final secondary = int.tryParse(settings['secondary_color'] ?? '');
    if (primary != null) _themeSettings.setPrimaryColor(Color(primary));
    if (secondary != null) _themeSettings.setSecondaryColor(Color(secondary));
    final preset =
        ColorPreset.values
            .where((p) => p.name == settings['color_preset'])
            .firstOrNull ??
        (primary != null || secondary != null
            ? ColorPreset.custom
            : ColorPreset.synq);
    final font =
        FontPreference.values
            .where((p) => p.name == settings['font_preference'])
            .firstOrNull ??
        FontPreference.system;
    final customPrimary =
        int.tryParse(settings['custom_primary_color'] ?? '') ??
        primary ??
        0xFFBDBF09;
    final customSecondary =
        int.tryParse(settings['custom_secondary_color'] ?? '') ??
        secondary ??
        0xFFD96C06;
    _themeSettings.restoreAccessibility(
      preset: preset,
      font: font,
      customPrimary: Color(customPrimary),
      customSecondary: Color(customSecondary),
    );
    await ConversationStore.load(service);
    try {
      await SharedStorage.cleanup();
    } catch (error) {
      debugPrint('SYNQ storage cleanup failed: $error');
    }
    try {
      await LanService.instance.start(profile['device_id'] as String);
    } catch (_) {
      // Keep saved conversations accessible when LAN sockets are unavailable.
    }
    _themeSettings.addListener(_saveTheme);
  }

  void _saveTheme() {
    final db = DatabaseService.instance!;
    db.saveSetting('theme_mode', _themeSettings.themeMode.name);
    db.saveSetting(
      'primary_color',
      _themeSettings.primaryColor.toARGB32().toString(),
    );
    db.saveSetting('color_preset', _themeSettings.preset.name);
    db.saveSetting('font_preference', _themeSettings.fontPreference.name);
    db.saveSetting(
      'custom_primary_color',
      _themeSettings.customPrimary.toARGB32().toString(),
    );
    db.saveSetting(
      'custom_secondary_color',
      _themeSettings.customSecondary.toARGB32().toString(),
    );
    db.saveSetting(
      'secondary_color',
      _themeSettings.secondaryColor.toARGB32().toString(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LanService.instance.stop();
    _themeSettings.removeListener(_saveTheme);
    _themeSettings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const MaterialApp(
        title: 'SYNQ',
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'SYNQ currently supports Android. Install the Android app to share files.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
    }
    return FutureBuilder<void>(
      future: _initialization,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return MaterialApp(
            home: Scaffold(
              body: Center(
                child: Text(
                  'Could not open local storage. Restart SYNQ and check available storage.',
                ),
              ),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const MaterialApp(
            home: Scaffold(body: Center(child: CircularProgressIndicator())),
          );
        }
        return ListenableBuilder(
          listenable: _themeSettings,
          builder: (context, _) {
            return MaterialApp(
              title: 'SYNQ',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(
                primary: AppTheme.accessibleAccent(
                  _themeSettings.primaryColor,
                  Brightness.light,
                ),
                secondary: AppTheme.accessibleAccent(
                  _themeSettings.secondaryColor,
                  Brightness.light,
                ),
              ),
              darkTheme: AppTheme.dark(
                primary: AppTheme.accessibleAccent(
                  _themeSettings.primaryColor,
                  Brightness.dark,
                ),
                secondary: AppTheme.accessibleAccent(
                  _themeSettings.secondaryColor,
                  Brightness.dark,
                ),
              ),
              themeMode: _themeSettings.themeMode,
              builder: (context, child) {
                final media = MediaQuery.of(context);
                final factor = switch (_themeSettings.fontPreference) {
                  FontPreference.system => 1.0,
                  FontPreference.large => 1.2,
                  FontPreference.extraLarge => 1.4,
                };
                return MediaQuery(
                  data: media.copyWith(
                    textScaler: _PreferenceTextScaler(media.textScaler, factor),
                  ),
                  child: child!,
                );
              },
              home: SplashScreen(themeSettings: _themeSettings),
            );
          },
        );
      },
    );
  }
}

class _PreferenceTextScaler extends TextScaler {
  const _PreferenceTextScaler(this.system, this.factor);
  final TextScaler system;
  final double factor;
  @override
  double scale(double fontSize) => system.scale(fontSize) * factor;
  @override
  double get textScaleFactor => system.scale(1) * factor;
}
