import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_settings.dart';
import '../onboarding/onboarding_screen.dart';
import '../home/home_shell.dart';
import '../../core/models/user_profile.dart';

/// Splash screen shown on launch for 2 seconds before navigating to the
/// onboarding screen. Displays the SYNQ logo, app name, tagline, and an
/// animated three-dot loading indicator.
class SplashScreen extends StatefulWidget {
  final ThemeSettings themeSettings;

  const SplashScreen({super.key, required this.themeSettings});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  // Three separate controllers so each dot can be staggered independently.
  late final List<AnimationController> _dotControllers;
  late final List<Animation<double>> _dotScales;
  late final List<Animation<double>> _dotOpacities;

  static const _dotCount = 3;
  static const _dotDelays = [0, 180, 360]; // milliseconds

  @override
  void initState() {
    super.initState();

    _dotControllers = List.generate(_dotCount, (_) {
      return AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1500),
      );
    });

    _dotScales = _dotControllers.map((c) {
      return TweenSequence<double>([
        TweenSequenceItem(
          tween: Tween(
            begin: 0.85,
            end: 1.0,
          ).chain(CurveTween(curve: Curves.easeInOut)),
          weight: 35,
        ),
        TweenSequenceItem(
          tween: Tween(
            begin: 1.0,
            end: 0.85,
          ).chain(CurveTween(curve: Curves.easeInOut)),
          weight: 35,
        ),
        TweenSequenceItem(tween: ConstantTween(0.85), weight: 30),
      ]).animate(c);
    }).toList();

    _dotOpacities = _dotControllers.map((c) {
      return TweenSequence<double>([
        TweenSequenceItem(
          tween: Tween(
            begin: 0.45,
            end: 1.0,
          ).chain(CurveTween(curve: Curves.easeInOut)),
          weight: 35,
        ),
        TweenSequenceItem(
          tween: Tween(
            begin: 1.0,
            end: 0.45,
          ).chain(CurveTween(curve: Curves.easeInOut)),
          weight: 35,
        ),
        TweenSequenceItem(tween: ConstantTween(0.45), weight: 30),
      ]).animate(c);
    }).toList();

    // Start each dot controller after its staggered delay, then repeat.
    for (var i = 0; i < _dotCount; i++) {
      Future.delayed(Duration(milliseconds: _dotDelays[i]), () {
        if (mounted &&
            !(MediaQuery.maybeOf(context)?.disableAnimations ?? false)) {
          _dotControllers[i].repeat();
        }
      });
    }

    // Navigate after 2 seconds.
    Timer(const Duration(seconds: 2), _navigateToPreview);
  }

  void _navigateToPreview() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => UserProfile.displayName.isEmpty
            ? OnboardingScreen(themeSettings: widget.themeSettings)
            : HomeShell(
                themeSettings: widget.themeSettings,
                displayName: UserProfile.displayName,
              ),
      ),
    );
  }

  @override
  void dispose() {
    for (final c in _dotControllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: Stack(
        children: [
          // ── Center content (logo + name + tagline) ──────────────────────
          Positioned(
            top: screenHeight * 0.44 - _centerContentHeight / 2,
            left: 0,
            right: 0,
            child: _CenterContent(colorScheme: colorScheme),
          ),

          // ── Loading dots (pinned near bottom) ───────────────────────────
          Positioned(
            bottom: 100,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_dotCount, (i) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: AnimatedBuilder(
                    animation: _dotControllers[i],
                    builder: (context, child) {
                      return Opacity(
                        opacity: _dotOpacities[i].value,
                        child: Transform.scale(
                          scale: _dotScales[i].value,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

// Approximate height used to vertically center the content block at 44%.
// Keeps the layout math readable without measuring widgets at runtime.
const double _centerContentHeight = 260.0;

class _CenterContent extends StatelessWidget {
  final ColorScheme colorScheme;

  const _CenterContent({required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final logoSize = screenWidth * 0.35;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Logo
        Image.asset(
          'assets/SYNQ Orbit Wi\u2011Fi Logo.png',
          width: logoSize.clamp(120.0, 180.0),
          height: logoSize.clamp(120.0, 180.0),
          fit: BoxFit.contain,
          semanticLabel: 'SYNQ logo',
        ),
        const SizedBox(height: 24),

        // App name
        Text(
          'SYNQ',
          style: TextStyle(
            fontSize: 47,
            fontWeight: FontWeight.w800,
            letterSpacing: 7,
            color: colorScheme.onSurface,
            height: 1,
          ),
        ),
        const SizedBox(height: 9),

        // Tagline
        Text(
          'Share. Connect. Sync.',
          style: TextStyle(
            fontSize: 16,
            color: AppColors.graphite == colorScheme.onSurface
                ? AppColors.graphite.withValues(alpha: 0.55)
                : AppColors.platinum.withValues(alpha: 0.65),
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
