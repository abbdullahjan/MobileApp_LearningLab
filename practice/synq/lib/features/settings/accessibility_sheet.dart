import 'package:flutter/material.dart';

import '../../core/theme/theme_settings.dart';
import '../settings/appearance_sheet.dart';

Future<void> showAccessibilitySheet(
  BuildContext context,
  ThemeSettings settings,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _AccessibilitySheet(settings: settings),
);

class _AccessibilitySheet extends StatelessWidget {
  const _AccessibilitySheet({required this.settings});
  final ThemeSettings settings;

  static const names = <ColorPreset, String>{
    ColorPreset.synq: 'Default SYNQ',
    ColorPreset.protanopia: 'Protanopia (red vision deficiency)',
    ColorPreset.deuteranopia: 'Deuteranopia (green vision deficiency)',
    ColorPreset.tritanopia: 'Tritanopia (blue-yellow vision deficiency)',
    ColorPreset.monochrome: 'Monochrome / Grayscale',
    ColorPreset.highContrast: 'High Contrast',
    ColorPreset.custom: 'Custom Colors',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Accessibility',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close accessibility options',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Text size', style: Theme.of(context).textTheme.titleMedium),
              const Text(
                'Uses your system text size, with an optional increase.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final font in FontPreference.values)
                    ChoiceChip(
                      label: Text(switch (font) {
                        FontPreference.system => 'Default',
                        FontPreference.large => 'Large',
                        FontPreference.extraLarge => 'Extra Large',
                      }),
                      selected: settings.fontPreference == font,
                      onSelected: (_) => settings.setFontPreference(font),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Color vision',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Accents adapt to light and dark backgrounds for readability.',
              ),
              for (final preset in ColorPreset.values)
                Builder(
                  builder: (context) {
                    final selected = settings.preset == preset;
                    final colors =
                        presetColors[preset] ??
                        (settings.customPrimary, settings.customSecondary);
                    return ListTile(
                      minTileHeight: 56,
                      contentPadding: EdgeInsets.zero,
                      leading: ExcludeSemantics(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final color in [colors.$1, colors.$2])
                              Container(
                                width: 18,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: color,
                                  border: Border.all(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outline,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      title: Text(names[preset]!),
                      subtitle: preset == ColorPreset.custom
                          ? const Text('Edit primary and secondary hex colors')
                          : null,
                      trailing: selected
                          ? const Icon(Icons.check, semanticLabel: 'Selected')
                          : null,
                      selected: selected,
                      onTap: () {
                        settings.setPreset(preset);
                        if (preset == ColorPreset.custom) {
                          showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (_) =>
                                AppearanceSheet(themeSettings: settings),
                          );
                        }
                      },
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
