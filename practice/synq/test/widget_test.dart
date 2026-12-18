import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io';
import 'package:path/path.dart' as path;

import 'fixtures/mock_data.dart';
import 'package:synq/core/models/user_profile.dart';
import 'package:synq/core/models/chat.dart';
import 'package:synq/core/models/message.dart';
import 'package:synq/core/store/conversation_store.dart';
import 'package:synq/core/theme/app_theme.dart';
import 'package:synq/core/theme/app_colors.dart';
import 'package:synq/core/theme/theme_settings.dart';
import 'package:synq/features/splash/splash_screen.dart';
import 'package:synq/features/onboarding/onboarding_screen.dart';
import 'package:synq/features/profile/profile_screen.dart';
import 'package:synq/features/home/home_shell.dart';
import 'package:synq/features/conversation/conversation_screen.dart';
import 'package:synq/features/file_selection/file_selection_screen.dart';
import 'package:synq/features/settings/settings_screen.dart';

// ── Helpers ───────────────────────────────────────────────────────────────────

/// Skips past the 2-second splash timer.
Future<void> skipSplash(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

/// Builds a minimal [MaterialApp] wrapping [widget] with SYNQ themes.
Widget wrapWithApp(Widget widget) {
  return MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    home: widget,
  );
}

Future<void> waitForMessages(WidgetTester tester, String contact, int count) async {
  for (var i = 0; i < 30 && ConversationStore.messagesFor(contact).length < count; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }
}

void main() {
  late Directory fixtureDirectory;
  // The conversation store is static in-memory state shared across tests in
  // this file — reset it before each test so they stay independent.
  setUp(() {
    fixtureDirectory = Directory.systemTemp.createTempSync('synq_widget_');
    ConversationStore.reset();
    ConversationStore.chats.addAll(MockData.chats.map((chat) => Chat(id: chat.name, name: chat.name, initials: chat.initials, lastFileName: chat.lastFileName, time: chat.time, isNearby: chat.isNearby, unreadCount: chat.unreadCount)));
    ConversationStore.devices.addAll(MockData.nearbyDevices.map((device) => NearbyDevice(id: device.name, name: device.name, initials: device.initials, deviceType: device.deviceType, isAvailable: device.isAvailable)));
    ConversationStore.messagesFor('Ahmed').addAll(MockData.ahmedMessages.map((message) {
      final file = File(path.join(fixtureDirectory.path, message.fileName))..writeAsStringSync('fixture');
      return message.copyWith(localPath: file.path);
    }));
    FileSelectionScreen.testFiles = MockData.selectableFiles.map((file) {
      final local = File(path.join(fixtureDirectory.path, file.name))..writeAsStringSync('fixture');
      return SelectableFile(id: file.id, name: file.name, size: file.size, ext: file.ext, date: file.date, category: file.category, localPath: local.path);
    }).toList();
    UserProfile.displayName = '';
  });
  tearDown(() { fixtureDirectory.deleteSync(recursive: true); });

  // ── Sprint 2: Splash ───────────────────────────────────────────────────────

  testWidgets('Splash shows SYNQ name and tagline', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(SplashScreen(themeSettings: ThemeSettings())),
    );

    expect(find.text('SYNQ'), findsOneWidget);
    expect(find.text('Share. Connect. Sync.'), findsOneWidget);

    await skipSplash(tester);
  });

  testWidgets('Splash navigates to onboarding after 2 seconds', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(SplashScreen(themeSettings: ThemeSettings())),
    );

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

    await tester.pumpWidget(
      wrapWithApp(OnboardingScreen(themeSettings: settings)),
    );

    expect(find.text('SYNQ'), findsOneWidget);
    expect(find.text('Share without\nthe internet.'), findsOneWidget);
    expect(
      find.text(
        'Send files directly to nearby devices.\nNo mobile data. No cloud uploads.',
      ),
      findsOneWidget,
    );
    expect(find.text('Open SYNQ on both devices and connect to the same Wi-Fi or hotspot.'), findsOneWidget);
    expect(find.text('Choose a device in Nearby, open its chat, and select files. The recipient must accept each request.'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Get Started navigates to profile setup', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(SplashScreen(themeSettings: ThemeSettings())),
    );

    await skipSplash(tester);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    expect(find.text('Set up your profile'), findsOneWidget);
  });

  // ── Sprint 4: Profile Setup ────────────────────────────────────────────────

  testWidgets('Profile screen shows all required elements', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(ProfileScreen(themeSettings: settings)),
    );

    expect(find.text('Profile setup'), findsOneWidget);
    expect(find.text('Set up your profile'), findsOneWidget);
    expect(find.text('Display name'), findsOneWidget);
    expect(find.text('Local profile only'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Profile Continue blocked when name is empty', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(ProfileScreen(themeSettings: settings)),
    );

    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(find.text('Please enter a display name.'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Profile Continue navigates to home when name is provided', (
    tester,
  ) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(ProfileScreen(themeSettings: settings)),
    );

    await tester.enterText(find.byType(TextField), 'Mustafa');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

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

    await tester.tap(find.text('Nearby').last);
    await tester.pumpAndSettle();

    expect(find.text('Nearby devices'), findsOneWidget);
    expect(find.text('Discovery unavailable'), findsOneWidget);
    expect(find.text('Devices'), findsOneWidget);
    expect(find.text('Select multiple devices'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Bottom nav switches between Chats and Nearby', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    expect(find.text('SYNQ'), findsOneWidget);

    await tester.tap(find.text('Nearby').last);
    await tester.pumpAndSettle();

    expect(find.text('Nearby devices'), findsOneWidget);

    await tester.tap(find.text('Chats').last);
    await tester.pumpAndSettle();

    expect(find.text('SYNQ'), findsOneWidget);

    settings.dispose();
  });

  // ── Sprint 7: Individual chat ───────────────────────────────────────────────

  testWidgets('Tapping a chat row opens the conversation', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    await tester.tap(find.text('Ahmed'));
    await tester.pumpAndSettle();

    // Conversation header shows the contact and connection status.
    expect(find.text('Ahmed'), findsOneWidget);
    expect(find.text('Connected · Same network'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Select files'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Conversation shows mock file bubbles with statuses', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(
        const ConversationScreen(
          contactName: 'Ahmed',
          contactInitials: 'A',
          isNearby: true,
        ),
      ),
    );

    expect(find.text('Ahmed'), findsOneWidget);
    expect(find.text('Lecture Notes.pdf'), findsOneWidget);
    expect(find.text('Trip_Photos.zip'), findsOneWidget);
    expect(find.text('Murree_Trip.mp4'), findsOneWidget);
    expect(find.text('Ready to receive'), findsOneWidget);
    expect(find.text('Delivered'), findsOneWidget);

    // Verify tooltips for inline actions exist as icon semantics labels.
    expect(find.byTooltip('Accept file'), findsOneWidget);
    expect(find.byTooltip('Cancel transfer'), findsOneWidget);

    // Scroll down to reveal the last mock bubble (failed transfer).
    await tester.scrollUntilVisible(
      find.text('Presentation.pptx'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Presentation.pptx'), findsOneWidget);
    expect(find.text('Failed · Retry available'), findsOneWidget);
    expect(find.byTooltip('Retry transfer'), findsOneWidget);
  });

  testWidgets('Nearby device tap opens the conversation', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    await tester.tap(find.text('Nearby').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Abdullah Jan'));
    await tester.pumpAndSettle();

    expect(find.text('Connected · Same network'), findsOneWidget);
    expect(find.text('Select files'), findsOneWidget);

    settings.dispose();
  });

  testWidgets('Attachment button opens the category sheet', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const ConversationScreen(
          contactName: 'Ahmed',
          contactInitials: 'A',
          isNearby: true,
        ),
      ),
    );

    await tester.tap(find.text('Select files'));
    await tester.pumpAndSettle();

    // Sheet header and all six categories are visible.
    expect(find.text('Share files'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Videos'), findsOneWidget);
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('Apps (APKs)'), findsOneWidget);
    expect(find.text('Other files'), findsOneWidget);
    expect(find.byTooltip('Close attachment menu'), findsOneWidget);
  });

  // ── Sprint 9: File selection ───────────────────────────────────────────────

  testWidgets('File selection screen shows filters, search and summary', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(const FileSelectionScreen(initialCategory: 'All')),
    );

    expect(find.text('Select files'), findsOneWidget);
    expect(find.text('Search files'), findsOneWidget);
    expect(find.text('Recent files'), findsOneWidget);
    expect(find.text('Select all'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Docs'), findsOneWidget);
    expect(find.text('APKs'), findsOneWidget);
    expect(find.text('No files selected'), findsOneWidget);
    expect(find.text('Send'), findsOneWidget);
  });

  testWidgets('Send is disabled until a file is selected', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(const FileSelectionScreen(initialCategory: 'All')),
    );

    final sendButton = find.widgetWithText(FilledButton, 'Send');
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);

    // Select the first file row.
    await tester.tap(find.text('Lecture Notes.pdf'));
    await tester.pumpAndSettle();

    expect(find.text('1 file selected'), findsOneWidget);
    expect(find.text('12.4 MB · Original quality'), findsOneWidget);
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNotNull);

    // Deselect — summary resets and Send disables again.
    await tester.tap(find.text('Lecture Notes.pdf'));
    await tester.pumpAndSettle();

    expect(find.text('No files selected'), findsOneWidget);
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);
  });

  testWidgets('Attachment category opens file selection with that filter', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(
        const ConversationScreen(
          contactName: 'Ahmed',
          contactInitials: 'A',
          isNearby: true,
        ),
      ),
    );

    // Open the attachment sheet.
    await tester.tap(find.text('Select files'));
    await tester.pumpAndSettle();

    // Pick the Documents category.
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();

    // File selection is now open, pre-filtered to Docs.
    expect(find.text('Select files'), findsOneWidget);
    expect(find.text('Lecture Notes.pdf'), findsOneWidget);
    expect(find.text('Trip_Video.mp4'), findsNothing); // Videos excluded
  });

  testWidgets('Sending files returns bubbles to the conversation', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(
        const ConversationScreen(
          contactName: 'Ahmed',
          contactInitials: 'A',
          isNearby: true,
        ),
      ),
    );

    // Open sheet → Documents → file selection.
    await tester.tap(find.text('Select files'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();

    // Select two files and send.
    await tester.tap(find.text('Lecture Notes.pdf'));
    await tester.pump();
    await tester.tap(find.text('HCI Presentation.pptx'));
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    // Back on the conversation — mock bubbles still visible.
    expect(find.text('Ahmed'), findsOneWidget);
    expect(find.text('Trip_Photos.zip'), findsOneWidget);

    // The newly sent bubble sits at the bottom of the history — scroll to it.
    // Note: mock history already contains 'Lecture Notes.pdf' (incoming), so we
    // assert on the newly selected file that was not already in the history.
    await waitForMessages(tester, 'Ahmed', 7);
    expect(ConversationStore.messagesFor('Ahmed').any((message) => message.fileName == 'HCI Presentation.pptx'), isTrue);
  });

  // ── Sprint 10: Forward to ───────────────────────────────────────────────────

  testWidgets('Forward icon opens Forward to with recipients and sections', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(
        const ConversationScreen(
          contactName: 'Ahmed',
          contactInitials: 'A',
          isNearby: true,
        ),
      ),
    );

    // Open the Forward to screen from the delivered bubble's forward icon.
    await tester.tap(find.byTooltip('Forward file').first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(find.text('Forward to'), findsOneWidget);
    expect(find.text('Search people or devices'), findsOneWidget);
    expect(find.text('Recent chats'), findsOneWidget);
    expect(find.text('Nearby devices'), findsOneWidget);
    expect(find.text('No recipients selected'), findsOneWidget);

    // Forward starts disabled.
    final forwardButton = find.widgetWithText(FilledButton, 'Forward');
    expect(tester.widget<FilledButton>(forwardButton).onPressed, isNull);
  });

  testWidgets('Forward selection respects connectivity and forwards copies', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(
        const ConversationScreen(
          contactName: 'Ahmed',
          contactInitials: 'A',
          isNearby: true,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Forward file').first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    // Disconnected recipients are labelled and cannot be selected.
    expect(find.text('Not connected'), findsWidgets);
    await tester.tap(find.text('Bilal'));
    await tester.pump();
    expect(find.text('No recipients selected'), findsOneWidget);

    // Select two available recipients.
    await tester.tap(find.text('Ahmed'));
    await tester.pump();
    await tester.tap(find.text('Abdullah Jan'));
    await tester.pump();

    // Summary shows names and count.
    expect(find.text('Ahmed, Abdullah Jan'), findsOneWidget);
    expect(find.text('2 recipients · 1 file'), findsOneWidget);
    expect(find.text('2 selected'), findsOneWidget);

    // Forward is enabled again; tapping returns to the conversation.
    final forwardButton = find.widgetWithText(FilledButton, 'Forward');
    expect(tester.widget<FilledButton>(forwardButton).onPressed, isNotNull);

    await tester.tap(forwardButton);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    // Back on the conversation, with a confirmation snack bar.
    expect(find.text('Connected · Same network'), findsOneWidget);
    await waitForMessages(tester, 'Ahmed', 6);
    await waitForMessages(tester, 'Abdullah Jan', 1);

    // Forwarded copies were stored in the recipients' in-memory histories.
    expect(ConversationStore.messagesFor('Ahmed').length, 6);
    expect(ConversationStore.messagesFor('Abdullah Jan').length, 1);
    expect(ConversationStore.messagesFor('Ahmed').last.isOutgoing, true);
  });

  // ── Sprint 11: Chat information ─────────────────────────────────────────────

  testWidgets('Chat info opens from header and shows profile and files', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(
        const ConversationScreen(
          contactName: 'Ahmed',
          contactInitials: 'A',
          isNearby: true,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Open chat info'));
    await tester.pumpAndSettle();

    expect(find.text('Chat info'), findsOneWidget);
    expect(find.text('Ahmed'), findsOneWidget);
    expect(find.text('Connected on local network'), findsOneWidget);
    expect(find.text('Shared media'), findsOneWidget);
    expect(find.text('Shared documents'), findsOneWidget);
    expect(find.text('View all'), findsOneWidget);
    expect(find.text('Trip_01.jpg'), findsNothing);
    expect(find.text('Clear chat history'), findsOneWidget);

    // Documents are derived from the current conversation's messages.
    expect(find.text('Lecture Notes.pdf'), findsOneWidget);
    expect(find.text('Trip_Photos.zip'), findsOneWidget);
  });

  testWidgets('Clear chat history asks for confirmation and clears the chat', (
    tester,
  ) async {
    final messages = ConversationStore.messagesFor('Ahmed');
    messages[0] = messages[0].copyWith(status: TransferStatus.received);
    messages[1] = messages[1].copyWith(status: TransferStatus.failed);
    await tester.pumpWidget(
      wrapWithApp(
        const ConversationScreen(
          contactName: 'Ahmed',
          contactInitials: 'A',
          isNearby: true,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Open chat info'));
    await tester.pumpAndSettle();

    // Tapping Clear opens the confirmation dialog first. The row sits at
    // the bottom of the scroll view, so scroll it into view first.
    await tester.scrollUntilVisible(
      find.text('Clear chat history'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Clear chat history'));
    await tester.pumpAndSettle();

    expect(find.text('Clear chat history?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);

    // Cancel keeps the history intact.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(ConversationStore.messagesFor('Ahmed').length, 5);

    // Confirming clears the store and returns to an empty conversation.
    await tester.tap(find.text('Clear chat history'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(ConversationStore.messagesFor('Ahmed'), isEmpty);
    expect(find.text('Lecture Notes.pdf'), findsNothing);
    expect(find.text('Trip_Photos.zip'), findsNothing);
    expect(find.text('Today'), findsOneWidget); // date pill remains
  });

  testWidgets('Sent files persist in memory across navigation', (tester) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    // Open Ahmed's conversation and send one file through the picker flow.
    await tester.tap(find.text('Ahmed'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select files'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HCI Presentation.pptx'));
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    await waitForMessages(tester, 'Ahmed', 6);

    // Leave the conversation and reopen it from the home list.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahmed'));
    await tester.pumpAndSettle();

    // The previously sent file is still in the in-memory history.
    expect(ConversationStore.messagesFor('Ahmed').any((message) => message.fileName == 'HCI Presentation.pptx'), isTrue);

    settings.dispose();
  });

  // ── Sprint 12: Settings ─────────────────────────────────────────────────────

  testWidgets('Settings opens from the home menu and lists all sections', (
    tester,
  ) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(HomeShell(themeSettings: settings, displayName: 'Mustafa')),
    );

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Mustafa'), findsOneWidget);
    expect(find.text('Edit your profile'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Connection'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Privacy'), findsOneWidget);
    expect(find.text('Help & support'), findsOneWidget);
    expect(find.text('About SYNQ'), findsOneWidget);

    // Unimplemented options are clearly marked.
    expect(find.text('Coming soon'), findsWidgets);

    settings.dispose();
  });

  testWidgets('Appearance sheet switches the theme through ThemeSettings', (
    tester,
  ) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(
        SettingsScreen(themeSettings: settings, displayName: 'Mustafa'),
      ),
    );

    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();

    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Customize colors'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(settings.isDarkMode, true);

    // The sheet may have been dismissed by the first tap — reopen it if so.
    if (find.text('Customize colors').evaluate().isEmpty) {
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();

    expect(settings.isDarkMode, false);

    settings.dispose();
  });

  testWidgets('Profile editing dialog updates the displayed name', (
    tester,
  ) async {
    final settings = ThemeSettings();

    await tester.pumpWidget(
      wrapWithApp(
        SettingsScreen(themeSettings: settings, displayName: 'Mustafa'),
      ),
    );

    await tester.tap(find.text('Edit your profile'));
    await tester.pumpAndSettle();

    expect(find.text('Edit profile'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Zoha');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Zoha'), findsOneWidget);
    expect(find.text('Mustafa'), findsNothing);

    settings.dispose();
  });

  testWidgets('Custom accent colors can be applied and reset', (tester) async {
    final settings = ThemeSettings();
    await tester.pumpWidget(wrapWithApp(SettingsScreen(themeSettings: settings, displayName: 'Mustafa')));
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Primary accent'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '#123456');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(settings.primaryColor, const Color(0xFF123456));
    await tester.ensureVisible(find.text('Secondary accent'));
    await tester.tap(find.text('Secondary accent'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '#ABCDEF');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(settings.secondaryColor, const Color(0xFFABCDEF));
    await tester.ensureVisible(find.text('Reset colors'));
    await tester.tap(find.text('Reset colors'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(settings.primaryColor, AppColors.goldenGlow);
    expect(settings.secondaryColor, AppColors.chocolate);
    settings.dispose();
  });
}
