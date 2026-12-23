import 'package:flutter/material.dart';

import '../../core/store/conversation_store.dart';
import '../../core/models/message.dart';
import '../../core/theme/app_colors.dart';

/// Chat information screen — shows the recipient's profile, connection
/// status, previously shared media/documents, and a clear-history action.
///
/// Pops with `true` when the chat history was cleared, so the conversation
/// screen can refresh.
class ChatInfoScreen extends StatefulWidget {
  final String contactName;
  final String contactInitials;
  final bool isNearby;
  final String? conversationId;

  const ChatInfoScreen({
    super.key,
    required this.contactName,
    required this.contactInitials,
    required this.isNearby,
    this.conversationId,
  });

  @override
  State<ChatInfoScreen> createState() => _ChatInfoScreenState();
}

class _ChatInfoScreenState extends State<ChatInfoScreen> {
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

  void _confirmClearHistory() {
    final messages = ConversationStore.messagesFor(
      widget.conversationId ?? widget.contactName,
    );
    if (messages.any(
      (message) =>
          message.status == TransferStatus.sending ||
          message.status == TransferStatus.readyToReceive,
    )) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Transfers in progress'),
          content: const Text(
            'Finish, cancel or decline the active transfers before clearing this chat.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear chat history?'),
        content: const Text(
          'Transfer records in this chat will be removed. Files stored on your device will remain. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await ConversationStore.clear(
                widget.conversationId ?? widget.contactName,
              );
              if (!ctx.mounted || !mounted) return;
              Navigator.of(ctx).pop(); // close dialog
              Navigator.of(context).pop(true); // back to conversation
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.conversationId ?? widget.contactName;
    final known =
        ConversationStore.devices.any((device) => device.id == id) ||
        ConversationStore.chats.any((chat) => chat.id == id);
    final availability = known
        ? ConversationStore.availabilityFor(id)
        : (widget.isNearby
              ? PeerAvailability.connected
              : PeerAvailability.disconnected);
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);

    final messages = ConversationStore.messagesFor(
      widget.conversationId ?? widget.contactName,
    );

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
                    'Chat info',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),

            // ── Body ─────────────────────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Contact profile header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 15, 20, 20),
                      child: Column(
                        children: [
                          SizedBox(
                            width: 88,
                            height: 88,
                            child: Stack(
                              children: [
                                Container(
                                  width: 88,
                                  height: 88,
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    widget.contactInitials,
                                    style: TextStyle(
                                      fontSize: 29,
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                                if (availability == PeerAvailability.connected)
                                  Positioned(
                                    right: 0,
                                    bottom: 1,
                                    child: Container(
                                      width: 18,
                                      height: 18,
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
                          const SizedBox(height: 13),
                          Text(
                            widget.contactName,
                            style: TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.wifi,
                                size: 16,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                switch (availability) {
                                  PeerAvailability.connected =>
                                    'Connected on local network',
                                  PeerAvailability.checking =>
                                    'Checking connection...',
                                  PeerAvailability.disconnected =>
                                    'Not connected',
                                },
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // ── Shared media ─────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 10, 22, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Shared media',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: null, // full gallery comes later
                            style: TextButton.styleFrom(
                              foregroundColor: colorScheme.primary,
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            child: const Text('View all'),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: messages
                            .where(
                              (m) =>
                                  {'jpg', 'jpeg', 'png', 'mp4', 'mov'}.contains(
                                    m.fileExt.toLowerCase().replaceFirst(
                                      '.',
                                      '',
                                    ),
                                  ),
                            )
                            .take(3)
                            .map(
                              (m) => Expanded(
                                child: _MediaTile(
                                  icon:
                                      {'mp4', 'mov'}.contains(
                                        m.fileExt.toLowerCase().replaceFirst(
                                          '.',
                                          '',
                                        ),
                                      )
                                      ? Icons.play_circle_outline
                                      : Icons.image_outlined,
                                  label: m.fileName,
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),

                    // ── Shared documents ─────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
                      child: Text(
                        'Shared documents',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (messages.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
                        child: Text(
                          'No files shared yet.',
                          style: TextStyle(fontSize: 12, color: mutedColor),
                        ),
                      )
                    else
                      ...messages.map(
                        (m) => _DocumentRow(
                          fileName: m.fileName,
                          size: m.fileSize,
                          ext: m.fileExt,
                          mutedColor: mutedColor,
                        ),
                      ),

                    // ── Auto-accept incoming files ─────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: Row(
                        children: [
                          Icon(
                            Icons.download_done_outlined,
                            size: 22,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Auto-accept files',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  'Offers from this device start without asking. SYNQ does not authenticate peers.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: mutedColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: ConversationStore.autoAcceptFor(id),
                            onChanged: (value) =>
                                ConversationStore.setAutoAccept(id, value),
                          ),
                        ],
                      ),
                    ),

                    // ── Clear chat history ──────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                      child: GestureDetector(
                        onTap: _confirmClearHistory,
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 22,
                              color: colorScheme.secondary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Clear chat history',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.secondary,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    'Remove transfer records from this chat.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: mutedColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right, color: mutedColor),
                          ],
                        ),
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

// ── Media tile ────────────────────────────────────────────────────────────────

class _MediaTile extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MediaTile({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);

    return Container(
      constraints: const BoxConstraints(minHeight: 94),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 29, color: colorScheme.primary),
          const SizedBox(height: 9),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: mutedColor),
          ),
        ],
      ),
    );
  }
}

// ── Document row ───────────────────────────────────────────────────────────────

class _DocumentRow extends StatelessWidget {
  final String fileName;
  final String size;
  final String ext;
  final Color mutedColor;

  const _DocumentRow({
    required this.fileName,
    required this.size,
    required this.ext,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 44,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.insert_drive_file_outlined,
                  size: 19,
                  color: colorScheme.secondary,
                ),
                Text(
                  ext,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.secondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '$size · Today',
                  style: TextStyle(fontSize: 11, color: mutedColor),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, size: 18, color: mutedColor),
        ],
      ),
    );
  }
}
