import 'package:flutter/material.dart';

import '../../core/store/conversation_store.dart';
import '../../core/models/user_profile.dart';
import '../../core/models/chat.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_settings.dart';
import '../conversation/conversation_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/accessibility_sheet.dart';

/// Home / Chats screen — shows the full list of recent conversations.
class ChatsScreen extends StatefulWidget {
  final ThemeSettings themeSettings;
  final String displayName;
  final VoidCallback? onOpenNearby;

  const ChatsScreen({
    super.key,
    required this.themeSettings,
    required this.displayName,
    this.onOpenNearby,
  });

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  String _searchQuery = '';
  String _activeFilter = 'All';

  Future<void> _chatOptions(Chat chat) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                ConversationStore.isTrusted(chat.id)
                    ? Icons.shield_outlined
                    : Icons.verified_user_outlined,
              ),
              title: Text(
                ConversationStore.isTrusted(chat.id)
                    ? 'Untrust Contact'
                    : 'Trust Contact',
              ),
              onTap: () => Navigator.pop(context, 'trust'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete Chat'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'trust') {
      final trusted = !ConversationStore.isTrusted(chat.id);
      try {
        await ConversationStore.setTrust(chat.id, trusted);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                trusted
                    ? 'Contact trusted. Incoming files will be accepted automatically.'
                    : 'Contact untrusted. Incoming files will require your approval.',
              ),
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not update trust. Please try again.'),
            ),
          );
        }
      }
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete chat?'),
        content: Text(
          'Delete your conversation with ${chat.name}? Downloaded files will be kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final deleted = await ConversationStore.deleteChat(chat.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deleted ? 'Chat deleted. Downloaded files were kept.' : 'Finish or cancel active file transfers before deleting this chat.',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete the chat. Please try again.'),
          ),
        );
      }
    }
  }

  List<Chat> get _filteredChats {
    var chats = ConversationStore.chats;

    if (_activeFilter == 'Unread') {
      chats = chats.where((c) => c.unreadCount > 0).toList();
    } else if (_activeFilter == 'Nearby') {
      chats = chats.where((c) => c.isNearby).toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      chats = chats
          .where(
            (c) =>
                c.name.toLowerCase().contains(q) ||
                c.lastFileName.toLowerCase().contains(q),
          )
          .toList();
    }

    return chats;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── App bar ──────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 10, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'SYNQ',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.7,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.accessibility_new,
                  color: colorScheme.onSurface,
                ),
                tooltip: 'Accessibility options',
                onPressed: () =>
                    showAccessibilitySheet(context, widget.themeSettings),
              ),
              IconButton(
                icon: Icon(Icons.wifi, color: colorScheme.onSurface),
                tooltip: 'Connection',
                onPressed: widget.onOpenNearby,
              ),
              IconButton(
                icon: Icon(Icons.more_vert, color: colorScheme.onSurface),
                tooltip: 'More options',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SettingsScreen(
                      themeSettings: widget.themeSettings,
                      displayName: UserProfile.displayName.isEmpty
                          ? widget.displayName
                          : UserProfile.displayName,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // ── Search bar ───────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const SizedBox(width: 13),
                Icon(Icons.search, size: 19, color: mutedColor),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search chats',
                      hintStyle: TextStyle(color: mutedColor, fontSize: 14),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    style: TextStyle(
                      fontSize: 14,
                      color: colorScheme.onSurface,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                ),
              ],
            ),
          ),
        ),

        // ── Filter chips ─────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Row(
            children: ['All', 'Unread', 'Nearby'].map((label) {
              final active = _activeFilter == label;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(() => _activeFilter = label),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? colorScheme.primary
                          : colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: active
                            ? colorScheme.onPrimary
                            : colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // ── Network status line ──────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 2, 22, 10),
          child: Row(
            children: [
              Icon(Icons.wifi, size: 16, color: colorScheme.onSurface),
              const SizedBox(width: 7),
              Text(
                'Local network',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),

        // ── Chat list ────────────────────────────────────────────────────
        Expanded(
          child: Stack(
            children: [
              if (_filteredChats.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(30),
                    child: Text(
                      _searchQuery.isNotEmpty ? 'No chats match your search.' : 'No conversations yet. Open Nearby to find a device and share a file.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else
                ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _filteredChats.length,
                  itemBuilder: (context, index) {
                    final chat = _filteredChats[index];
                    final isLast = index == _filteredChats.length - 1;
                    return _ChatRow(
                      chat: chat,
                      isLast: isLast,
                      mutedColor: mutedColor,
                      onLongPress: () => _chatOptions(chat),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ConversationScreen(
                            contactName: chat.name,
                            conversationId: chat.id,
                            contactInitials: chat.initials,
                            isNearby: chat.isNearby,
                          ),
                        ),
                      ),
                    );
                  },
                ),

              // ── New chat pill button ───────────────────────────────────
              Positioned(
                bottom: 16,
                right: 20,
                child: InkWell(
                  onTap: widget.onOpenNearby,
                  child: Container(
                    height: 47,
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline,
                          size: 19,
                          color: colorScheme.onPrimary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'New chat',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Chat row ───────────────────────────────────────────────────────────────────

class _ChatRow extends StatelessWidget {
  final Chat chat;
  final bool isLast;
  final Color mutedColor;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _ChatRow({
    required this.chat,
    required this.isLast,
    required this.mutedColor,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      onLongPress: onLongPress,
      label:
          '${chat.name}, ${switch (ConversationStore.availabilityFor(chat.id)) {
            PeerAvailability.connected => 'nearby',
            PeerAvailability.checking => 'checking connection',
            PeerAvailability.disconnected => 'offline',
          }}, last file ${chat.lastFileName}${chat.unreadCount > 0 ? ', ${chat.unreadCount} unread' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          decoration: BoxDecoration(
            border: isLast
                ? null
                : Border(
                    bottom: BorderSide(
                      color: colorScheme.outlineVariant,
                      width: 0.8,
                    ),
                  ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 9),
            child: Row(
              children: [
                // Avatar with optional online dot
                SizedBox(
                  width: 49,
                  height: 49,
                  child: Stack(
                    children: [
                      Container(
                        width: 49,
                        height: 49,
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          chat.initials,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (chat.isNearby)
                        Positioned(
                          right: 0,
                          bottom: 1,
                          child: Container(
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colorScheme.surface,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(width: 12),

                // Name + last file
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        chat.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            chat.lastText.isNotEmpty
                                ? Icons.chat_bubble_outline
                                : Icons.insert_drive_file_outlined,
                            size: 15,
                            color: mutedColor,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              chat.lastText.isNotEmpty
                                  ? chat.lastText
                                  : chat.lastFileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: mutedColor),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // Time + availability + unread badge
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      chat.time,
                      style: TextStyle(fontSize: 10, color: mutedColor),
                    ),
                    const SizedBox(height: 6),
                    Text(switch (ConversationStore.availabilityFor(chat.id)) {
                      PeerAvailability.connected => 'Nearby',
                      PeerAvailability.checking => 'Checking connection...',
                      PeerAvailability.disconnected => 'Offline',
                    }, style: TextStyle(fontSize: 10, color: mutedColor)),
                    if (chat.unreadCount > 0) ...[
                      const SizedBox(height: 4),
                      Container(
                        constraints: const BoxConstraints(
                          minWidth: 23,
                          minHeight: 23,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${chat.unreadCount}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
