import 'package:flutter/material.dart';

import '../../core/theme/theme_settings.dart';
import '../../core/store/conversation_store.dart';
import '../chats/chats_screen.dart';
import '../nearby_devices/nearby_devices_screen.dart';

/// Shell widget that owns the two-tab bottom navigation (Chats / Nearby).
/// Uses [IndexedStack] so each tab retains its scroll position.
class HomeShell extends StatefulWidget {
  final ThemeSettings themeSettings;
  final String displayName;

  const HomeShell({
    super.key,
    required this.themeSettings,
    required this.displayName,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    ConversationStore.changes.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    ConversationStore.changes.removeListener(_refresh);
    super.dispose();
  }

  static const _tabs = [
    _TabInfo(label: 'Chats', icon: Icons.chat_bubble_outline),
    _TabInfo(label: 'Nearby', icon: Icons.wifi),
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: IndexedStack(
          index: _currentIndex,
          children: [
            ChatsScreen(
              themeSettings: widget.themeSettings,
              displayName: widget.displayName,
              onOpenNearby: () => setState(() => _currentIndex = 1),
            ),
            NearbyDevicesScreen(themeSettings: widget.themeSettings),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          border: Border(
            top: BorderSide(color: colorScheme.outlineVariant, width: 0.8),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 3),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(_tabs.length, (i) {
                final tab = _tabs[i];
                final active = _currentIndex == i;

                return Semantics(
                  button: true,
                  selected: active,
                  label: tab.label,
                  child: InkWell(
                    onTap: () => setState(() => _currentIndex = i),
                    child: SizedBox(
                      width: 110,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? colorScheme.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              tab.icon,
                              size: 22,
                              color: active
                                  ? colorScheme.onPrimary
                                  : colorScheme.onSurface.withValues(
                                      alpha: 0.5,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            tab.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: active
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: active
                                  ? colorScheme.onSurface
                                  : colorScheme.onSurface.withValues(
                                      alpha: 0.5,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabInfo {
  final String label;
  final IconData icon;
  const _TabInfo({required this.label, required this.icon});
}
