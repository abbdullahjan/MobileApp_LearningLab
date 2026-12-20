import 'package:flutter/material.dart';

import '../../core/theme/theme_settings.dart';

class AppearanceSheet extends StatelessWidget {
  final ThemeSettings themeSettings;
  const AppearanceSheet({super.key, required this.themeSettings});

  Future<void> _editColor(BuildContext context, {required bool primary}) async {
    final color = primary
        ? themeSettings.primaryColor
        : themeSettings.secondaryColor;
    var value = color
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .substring(2)
        .toUpperCase();
    final formKey = GlobalKey<FormState>();
    final chosen = await showDialog<Color>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(primary ? 'Primary accent' : 'Secondary accent'),
        content: Form(
          key: formKey,
          child: TextFormField(
            initialValue: value,
            onChanged: (text) => value = text,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            maxLength: 7,
            decoration: const InputDecoration(
              labelText: 'Hex color',
              hintText: '#BDBF09',
              helperText: 'Enter six hexadecimal digits, for example #BDBF09.',
            ),
            validator: (value) =>
                RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(value?.trim() ?? '')
                ? null
                : 'Enter a color such as #BDBF09.',
            onFieldSubmitted: (_) {
              if (formKey.currentState!.validate()) {
                Navigator.pop(
                  dialogContext,
                  Color(
                    0xFF000000 |
                        int.parse(
                          value.trim().replaceFirst('#', ''),
                          radix: 16,
                        ),
                  ),
                );
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(
                  dialogContext,
                  Color(
                    0xFF000000 |
                        int.parse(
                          value.trim().replaceFirst('#', ''),
                          radix: 16,
                        ),
                  ),
                );
              }
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (chosen != null) {
      if (primary) {
        themeSettings.setPrimaryColor(chosen);
      } else {
        themeSettings.setSecondaryColor(chosen);
      }
    }
  }

  Future<void> _reset(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset accent colors?'),
        content: const Text(
          'Restore Golden Glow and Chocolate as your accent colors?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirm == true) themeSettings.resetColors();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeSettings,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        String hex(Color color) =>
            '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
        double contrast(Color a, Color b) {
          final x = a.computeLuminance(), y = b.computeLuminance();
          return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
        }

        return Material(
          color: scheme.surfaceContainerHighest,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.viewInsetsOf(context).bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Appearance',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Light'),
                        selected: themeSettings.themeMode == ThemeMode.light,
                        onSelected: (_) =>
                            themeSettings.setThemeMode(ThemeMode.light),
                      ),
                      ChoiceChip(
                        label: const Text('Dark'),
                        selected: themeSettings.themeMode == ThemeMode.dark,
                        onSelected: (_) =>
                            themeSettings.setThemeMode(ThemeMode.dark),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Customize colors',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Set accent colors using hex values. Check readability in both themes after changing them.',
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    minTileHeight: 48,
                    leading: _ColorSwatch(color: themeSettings.primaryColor),
                    title: const Text('Primary accent'),
                    subtitle: Text(hex(themeSettings.primaryColor)),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () => _editColor(context, primary: true),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    minTileHeight: 48,
                    leading: _ColorSwatch(color: themeSettings.secondaryColor),
                    title: const Text('Secondary accent'),
                    subtitle: Text(hex(themeSettings.secondaryColor)),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () => _editColor(context, primary: false),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _reset(context),
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Reset colors'),
                  ),
                  if (contrast(themeSettings.primaryColor, scheme.surface) <
                          3 ||
                      contrast(themeSettings.secondaryColor, scheme.surface) <
                          3)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'One or more accents may be hard to distinguish from this background. Choose a more contrasting color if needed.',
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  final Color color;
  const _ColorSwatch({required this.color});
  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Theme.of(context).colorScheme.onSurface),
    ),
  );
}
