import 'package:flutter/material.dart';

import '../../core/models/user_profile.dart';
import '../../core/store/database_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_settings.dart';
import 'appearance_sheet.dart';
import 'accessibility_sheet.dart';

/// Settings screen — shows the current user's profile, appearance controls
/// (light / dark theme switching via [ThemeSettings]) and placeholder rows
/// for options that are not implemented yet.
class SettingsScreen extends StatefulWidget {
  final ThemeSettings themeSettings;
  final String displayName;

  const SettingsScreen({
    super.key,
    required this.themeSettings,
    required this.displayName,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _nameController;
  late String _name;

  @override
  void initState() {
    super.initState();
    _name = widget.displayName;
    _nameController = TextEditingController(text: _name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _editProfile() async {
    _nameController.text = _name;
    final formKey = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit profile'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: _nameController,
            maxLength: 100,
            autofocus: true,
            validator: UserProfile.validateName,
            decoration: const InputDecoration(
              labelText: 'Display name',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final value = _nameController.text.trim();
              if (!formKey.currentState!.validate()) return;
              await DatabaseService.instance?.saveProfile(value);
              if (!ctx.mounted || !mounted) return;
              setState(() => _name = value);
              UserProfile.displayName = value;
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Profile updated.')));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAppearanceSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => AppearanceSheet(themeSettings: widget.themeSettings),
    );
    if (mounted) setState(() {}); // refresh anything derived from the theme
  }

  Future<void> _showInformation(String title, String text) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: SelectableText(text)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── App bar ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(5, 0, 10, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.chevron_left,
                      color: colorScheme.onSurface,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Back',
                  ),
                  Text(
                    'Settings',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),

            // ── Profile card ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: GestureDetector(
                onTap: _editProfile,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 0,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(width: 0)),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 68,
                        height: 68,
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _name.isNotEmpty ? _name[0].toUpperCase() : '?',
                            style: TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _name,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Edit your profile',
                              style: TextStyle(fontSize: 12, color: mutedColor),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: mutedColor),
                    ],
                  ),
                ),
              ),
            ),

            // ── Settings rows ────────────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SettingsRow(
                      icon: Icons.accessibility_new,
                      title: 'Accessibility',
                      subtitle: 'Text size and color vision',
                      onTap: () =>
                          showAccessibilitySheet(context, widget.themeSettings),
                    ),
                    _SettingsRow(
                      icon: Icons.palette_outlined,
                      title: 'Appearance',
                      subtitle: widget.themeSettings.isDarkMode
                          ? 'Dark theme · Customize colors'
                          : 'Light theme · Customize colors',
                      onTap: _openAppearanceSheet,
                    ),
                    _SettingsRow(
                      icon: Icons.wifi,
                      title: 'Connection',
                      subtitle: 'Local network and device discovery',
                      soon: true,
                    ),
                    _SettingsRow(
                      icon: Icons.notifications_outlined,
                      title: 'Notifications',
                      subtitle: 'Incoming file alerts',
                      soon: true,
                    ),
                    _SettingsRow(
                      icon: Icons.shield_outlined,
                      title: 'Privacy',
                      subtitle: 'Visibility and receiving preferences',
                      soon: true,
                    ),
                    _SettingsRow(
                      icon: Icons.help_outline,
                      title: 'Help & support',
                      subtitle: 'Learn how to use SYNQ',
                      onTap: () => _showInformation(
                        'Help & support',
                        '1. Open SYNQ on both devices and connect them to the same Wi-Fi or hotspot.\n\n2. Open Nearby, choose an available device, then use the attachment button and Browse to select files. You can also select multiple devices.\n\n3. The recipient opens the conversation and accepts or declines each file. Keep SYNQ open until the transfer finishes.\n\nIf a device is missing, check Wi-Fi, local network permissions and that both apps are open. If a transfer fails, check the connection and the local file, then retry.\n\nUse a trusted local network: SYNQ does not yet authenticate peers or encrypt transfers. Verify the sender and filename before accepting.',
                      ),
                    ),
                    _SettingsRow(
                      icon: Icons.info_outline,
                      title: 'About SYNQ',
                      subtitle: 'Version and app information',
                      onTap: () => _showInformation(
                        'About SYNQ',
                        'SYNQ 1.0.0\n\nSYNQ shares files directly between nearby devices over a local network. Conversation history and preferences are stored on this device.\n\nTransfers currently require SYNQ to remain open. Peer authentication and encryption are not implemented; use trusted local networks.',
                      ),
                    ),

                    // ── Brand footer ────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.only(top: 32, bottom: 24),
                      child: Column(
                        children: [
                          Image.asset(
                            'assets/SYNQ Orbit Wi\u2011Fi Logo.png',
                            width: 30,
                            height: 30,
                            fit: BoxFit.contain,
                            semanticLabel: 'SYNQ logo',
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'SYNQ',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Share. Connect. Sync.',
                            style: TextStyle(fontSize: 11, color: mutedColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Settings row ──────────────────────────────────────────────────────────────

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  /// Marks the option as not implemented yet.
  final bool soon;

  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.soon = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
        child: Row(
          children: [
            // Icon tile
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 23, color: colorScheme.primary),
            ),
            const SizedBox(width: 11),

            // Title + subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurface.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),

            // "Coming soon" badge for unimplemented options
            if (soon) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.secondary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Coming soon',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.secondary,
                  ),
                ),
              ),
            ] else if (onTap != null)
              Icon(
                Icons.chevron_right,
                size: 18,
                color: colorScheme.onSurface.withValues(alpha: 0.75),
              ),
          ],
        ),
      ),
    );
  }
}
