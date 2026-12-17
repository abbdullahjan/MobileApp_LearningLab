import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:synq/main.dart';
import 'package:synq/core/theme/app_theme.dart';
import 'package:synq/core/theme/theme_settings.dart';
import 'package:synq/features/splash/splash_screen.dart';
import 'package:synq/features/onboarding/onboarding_screen.dart';
import 'package:synq/features/profile/profile_screen.dart';
import 'package:synq/features/home/home_shell.dart';

// ── Helpers ───────────────────────────────────────────────────────────────────

/// Skips past the 2-second splash timer.
Future<void> skipSplash(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

/// Builds a minimal [MaterialApp] wrapping [widget] using default ThemeSettings.
Widget wrapWithApp(Widget widget) {
  return MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    home: widget,
  );
}

void main() {
  // ── Sprint 2: Splash ───────────────────────────────────────────────────────

  testWidgets('Splash shows SYNQ name and tagline', (tester) async {
    await tester.pumpWidget(const SynqApp());

    expect(find.text('SYNQ'), findsOneWidget);
    expect(find.text('Share. Connect. Sync.'), findsOneWidget);

    await skipSplash(tester);
  });

  testWidgets('Splash navigates to onboarding after 2 seconds', (tester) async {
    await tester.pumpWidget(const SynqApp());

    await skipSplash(tester);

    expect(find.text('Share without\nthe internet.'), findsOneWidget);
  });

  testWidgets('SplashScreen renders in isolation', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SplashScreen(themeSettings: settings),
      ),
    );

    expect(find.text('SYNQ'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    settings.dispose();
  });

  // ── Sprint 3: Onboarding ───────────────────────────────────────────────────

  testWidgets('Onboarding shows all required content', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(wrapWithApp(OnboardingScreen(themeSettings: settings)));

    expect(find.text('SYNQ'), findsOneWidget);
    expect(find.text('Share without\nthe internet.'), findsOneWidget);
    expect(
      find.text(
          'Send files directly to nearby devices.\nNo mobile data. No cloud uploads.'),
      findsOneWidget,
    );
    expect(find.text('Connect to the same Wi-Fi or hotspot.'), findsOneWidget);
    expect(find.text('Find a friend and share your files.'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Get Started navigates to profile setup', (tester) async {
    await tester.pumpWidget(const SynqApp());

    await skipSplash(tester);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    expect(find.text('Set up your profile'), findsOneWidget);
  });

  // ── Sprint 4: Profile Setup ────────────────────────────────────────────────

  testWidgets('Profile screen shows all required elements', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(wrapWithApp(ProfileScreen(themeSettings: settings)));

    expect(find.text('Profile setup'), findsOneWidget);
    expect(find.text('Set up your profile'), findsOneWidget);
    expect(find.text('Display name'), findsOneWidget);
    expect(find.text('Local profile only'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Profile Continue blocked when name is empty', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(wrapWithApp(ProfileScreen(themeSettings: settings)));

    // Tap Continue without entering a name.
    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(find.text('Please enter a display name.'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Profile Continue navigates to home when name is provided',
      (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(wrapWithApp(ProfileScreen(themeSettings: settings)));

    await tester.enterText(find.byType(TextField), 'Mustafa');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Home shell is now visible — both nav tabs are present.
    expect(find.text('Chats'), findsWidgets);
    expect(find.text('Nearby'), findsWidgets);

    settings.dispose();
  });

  // ── Sprint 5: Chats ────────────────────────────────────────────────────────

  testWidgets('Home shell starts on Chats tab', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    expect(find.text('SYNQ'), findsOneWidget);
    expect(find.text('Ahmed'), findsOneWidget);
    expect(find.text('Abdullah Jan'), findsOneWidget);
    expect(find.text('New chat'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Chats filter chips are present', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Unread'), findsOneWidget);
    expect(find.text('Nearby'), findsWidgets); // chip + nav tab

    settings.dispose();
  });

  // ── Sprint 6: Nearby Devices ───────────────────────────────────────────────

  testWidgets('Nearby tab shows devices', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    // Tap Nearby nav tab (the second one).
    final nearbyTabs = find.text('Nearby');
    await tester.tap(nearbyTabs.last);
    await tester.pumpAndSettle();

    expect(find.text('Nearby devices'), findsOneWidget);
    expect(find.text('Connected to local network'), findsOneWidget);
    expect(find.text('Available devices'), findsOneWidget);
    expect(find.text('Select multiple devices'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Nearby tab shows all 4 mock devices', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    final nearbyTabs = find.text('Nearby');
    await tester.tap(nearbyTabs.last);
    await tester.pumpAndSettle();

    // The section header shows the count of discovered devices.
    expect(find.text('4 found'), findsOneWidget);
    // First two devices are always visible above the fold.
    expect(find.text('Abdullah Jan'), findsOneWidget);
    expect(find.text('Hamza'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Bottom nav switches between Chats and Nearby', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    // Start on Chats — SYNQ heading visible.
    expect(find.text('SYNQ'), findsOneWidget);

    // Switch to Nearby.
    await tester.tap(find.text('Nearby').last);
    await tester.pumpAndSettle();

    expect(find.text('Nearby devices'), findsOneWidget);

    // Switch back to Chats.
    await tester.tap(find.text('Chats').last);
    await tester.pumpAndSettle();

    expect(find.text('SYNQ'), findsOneWidget);

    settings.dispose();
  });
}
