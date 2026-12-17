import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Temporary screen used to preview the SYNQ theme and logo.
/// Remove or replace this screen once real features are built.
class PreviewScreen extends StatelessWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const PreviewScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SYNQ'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Logo
                Image.asset(
                  'assets/SYNQ Orbit Wi\u2011Fi Logo.png',
                  width: 180,
                  height: 180,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 32),

                // App name
                Text(
                  'SYNQ',
                  style: textTheme.displayLarge?.copyWith(
                    fontSize: 48,
                    letterSpacing: 6,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),

                // Tagline
                Text(
                  'Share files. No internet needed.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 48),

                // Theme toggle button
                ElevatedButton.icon(
                  onPressed: onToggleTheme,
                  icon: Icon(
                    isDarkMode ? Icons.light_mode : Icons.dark_mode,
                    color: AppColors.graphite,
                  ),
                  label: Text(
                    isDarkMode ? 'Switch to Light' : 'Switch to Dark',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
