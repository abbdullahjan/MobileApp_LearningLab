import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_settings.dart';
import '../profile/profile_screen.dart';

/// Welcome / onboarding screen shown after the splash.
/// Explains direct device-to-device sharing and leads the user to Get Started.
class OnboardingScreen extends StatelessWidget {
  final ThemeSettings themeSettings;

  const OnboardingScreen({super.key, required this.themeSettings});

  void _onGetStarted(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(themeSettings: themeSettings),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Brand header ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 23, vertical: 15),
              child: Text(
                'SYNQ',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                  color: colorScheme.onSurface,
                ),
              ),
            ),

            // ── Scrollable body ───────────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Device-to-device illustration
                    _DeviceIllustration(colorScheme: colorScheme),

                    // Heading + description
                    _OnboardCopy(colorScheme: colorScheme),

                    const SizedBox(height: 26),

                    // "How it works" steps card
                    _HowItWorks(colorScheme: colorScheme),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // ── Get Started button (always visible at bottom) ─────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
              child: FilledButton.icon(
                onPressed: () => _onGetStarted(context),
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  minimumSize: const Size.fromHeight(48),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                icon: const Icon(Icons.arrow_forward, size: 19),
                iconAlignment: IconAlignment.end,
                label: const Text('Get started'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Device-to-device illustration ─────────────────────────────────────────────

class _DeviceIllustration extends StatelessWidget {
  final ColorScheme colorScheme;

  const _DeviceIllustration({required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 33, 22, 25),
      child: SizedBox(
        height: 180,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Left phone — sending a file
            _MiniPhone(
              colorScheme: colorScheme,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 47,
                    height: 47,
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.insert_drive_file_outlined,
                      size: 24,
                      color: colorScheme.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    'PDF',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 13),

            // Transfer link (Wi-Fi icon + arrow, stacked vertically)
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.wifi, size: 22, color: colorScheme.secondary),
                const SizedBox(height: 8),
                Icon(
                  Icons.arrow_forward,
                  size: 22,
                  color: colorScheme.secondary,
                ),
              ],
            ),

            const SizedBox(width: 13),

            // Right phone — file received
            _MiniPhone(
              colorScheme: colorScheme,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 47,
                    height: 47,
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.check,
                      size: 24,
                      color: colorScheme.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    'Received',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mini phone card used in the illustration.
class _MiniPhone extends StatelessWidget {
  final ColorScheme colorScheme;
  final Widget child;

  const _MiniPhone({required this.colorScheme, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 99,
      height: 168,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        border: Border.all(color: colorScheme.onSurface, width: 3),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Notch bar at top
          Positioned(
            top: 7,
            child: Container(
              width: 30,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

// ── Heading + description ──────────────────────────────────────────────────────

class _OnboardCopy extends StatelessWidget {
  final ColorScheme colorScheme;

  const _OnboardCopy({required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'Share without\nthe internet.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.bold,
              height: 1.08,
              letterSpacing: -1.2,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Send files directly to nearby devices.\nNo mobile data. No cloud uploads.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.6,
              color: AppColors.graphite == colorScheme.onSurface
                  ? AppColors.graphite.withValues(alpha: 0.55)
                  : AppColors.platinum.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}

// ── "How it works" card ────────────────────────────────────────────────────────

class _HowItWorks extends StatelessWidget {
  final ColorScheme colorScheme;

  const _HowItWorks({required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 22),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'How it works',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 15),
          _StepRow(
            number: '1',
            text: 'Open SYNQ on both devices and connect to the same Wi-Fi or hotspot.',
            colorScheme: colorScheme,
          ),
          const SizedBox(height: 15),
          _StepRow(
            number: '2',
            text: 'Choose a device in Nearby, open its chat, and select files. The recipient must accept each request.',
            colorScheme: colorScheme,
          ),
          const SizedBox(height: 15),
          Text(
            'Use a trusted local network. Devices are not authenticated and transfers are not encrypted.',
            style: TextStyle(color: colorScheme.onSurface, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  final String number;
  final String text;
  final ColorScheme colorScheme;

  const _StepRow({
    required this.number,
    required this.text,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Numbered badge
        Container(
          width: 23,
          height: 23,
          decoration: BoxDecoration(
            color: colorScheme.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            number,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: colorScheme.onPrimary,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12, color: colorScheme.onSurface),
          ),
        ),
      ],
    );
  }
}
