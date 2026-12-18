import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import 'dart:io';

import '../../core/models/message.dart';
import '../../core/store/conversation_store.dart';
import '../../core/store/shared_storage.dart';
import '../../core/network/lan_service.dart';
import '../../core/theme/app_colors.dart';
import '../chat_info/chat_info_screen.dart';
import '../file_selection/file_selection_screen.dart';
import '../forward_to/forward_to_screen.dart';

/// Individual conversation screen — displays file bubbles between this device
/// and a single contact. Tapping the attachment button opens the attachment
/// category sheet, which leads to file selection.
class ConversationScreen extends StatefulWidget {
  final String contactName;
  final String contactInitials;
  final bool isNearby;
  final String? conversationId;

  const ConversationScreen({
    super.key,
    required this.contactName,
    required this.contactInitials,
    required this.isNearby,
    this.conversationId,
  });

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  // Backed by the shared in-memory ConversationStore so history survives
  // navigation between screens.
  late final List<Message> _messages;
  String get _conversationId => widget.conversationId ?? widget.contactName;
  final Set<String> _exporting = {};

  Future<void> _exportOrShare(Message message) async {
    final source = message.localPath;
    if (source == null || _exporting.contains(message.id)) return;
    if (SharedStorage.isContent(source) || source.startsWith('/storage/')) {
      try {
        await SharedStorage.share(source);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not share the file. Check that it still exists.',
              ),
            ),
          );
        }
      }
      return;
    }
    setState(() => _exporting.add(message.id));
    StorageHandle? destination;
    try {
      if (!await SharedStorage.supported) {
        throw StateError(
          'Shared storage is not available on this Android version.',
        );
      }
      final file = File(source);
      final length = await file.length();
      destination = await SharedStorage.create(message.fileName);
      final sink = File(destination.path).openWrite();
      try {
        await sink.addStream(file.openRead());
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (await File(destination.path).length() != length) {
        throw StateError('The exported file is incomplete.');
      }
      await SharedStorage.publish(destination);
      await ConversationStore.updateMessage(
        _conversationId,
        message.copyWith(localPath: destination.uri),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'File saved to shared storage. The original was kept.',
            ),
          ),
        );
      }
    } catch (_) {
      if (destination != null) {
        try {
          await SharedStorage.discard(destination);
        } catch (_) {}
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save the file. Check that it exists, and check storage space and permissions.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting.remove(message.id));
    }
  }

  @override
  void initState() {
    super.initState();
    _messages = ConversationStore.messagesFor(
      widget.conversationId ?? widget.contactName,
    );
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

  Future<void> _openAttachmentSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _AttachmentSheet(
        onCategorySelected: (category) {
          Navigator.of(ctx).pop();
          _openFileSelection(category);
        },
      ),
    );
  }

  Future<void> _openFileSelection(String category) async {
    final sent = await Navigator.of(context).push<List<Message>>(
      MaterialPageRoute(
        builder: (_) => FileSelectionScreen(initialCategory: category),
      ),
    );
    if (sent != null && sent.isNotEmpty) {
      for (final file in sent) {
        if (file.localPath != null) {
          try {
            await LanService.instance.send(_conversationId, file.localPath!);
          } catch (_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Could not read the selected file. Choose it again and retry.',
                  ),
                ),
              );
            }
          }
        }
      }
    }
  }

  /// Opens the Forward To screen for [message]'s file and appends forwarded
  /// copies to each selected recipient's in-memory conversation.
  Future<void> _openForward(Message message) async {
    if (message.localPath == null ||
        !await SharedStorage.exists(message.localPath!)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The local file is no longer available.'),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    final recipients = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(builder: (_) => ForwardToScreen(fileCount: 1)),
    );

    if (recipients == null || recipients.isEmpty) return;
    if (!mounted) return;

    for (final id in recipients) {
      try {
        await LanService.instance.send(
          id,
          message.localPath!,
          fileName: message.fileName,
        );
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not read the local file. Check that it is still available.',
              ),
            ),
          );
        }
        return;
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('File requests sent.')));
  }

  Future<void> _actOnMessage(Message message) async {
    switch (message.status) {
      case TransferStatus.readyToReceive:
        final accepted = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Accept this file?'),
            content: Text(
              '${widget.contactName} wants to share ${message.fileName} (${message.fileSize}).\n\nUse a trusted network and verify the sender. SYNQ does not yet authenticate peers or encrypt transfers.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Not now'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Accept file'),
              ),
            ],
          ),
        );
        if (accepted == true) LanService.instance.accept(message.id);
      case TransferStatus.sending:
        await _confirmCancel(message);
      case TransferStatus.failed:
      case TransferStatus.interrupted:
        if (message.isOutgoing) {
          await LanService.instance.retry(_conversationId, message);
        }
      case TransferStatus.received:
      case TransferStatus.delivered:
        if (message.localPath == null ||
            !await SharedStorage.exists(message.localPath!)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('The local file is no longer available.'),
              ),
            );
          }
          return;
        }
        if (SharedStorage.isContent(message.localPath!)) {
          try {
            await SharedStorage.view(message.localPath!);
          } catch (_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Could not open this file. Check that it still exists and an app can open it.',
                  ),
                ),
              );
            }
          }
          return;
        }
        final result = await OpenFilex.open(message.localPath!);
        if (mounted && result.type != ResultType.done) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(result.message)));
        }
    }
  }

  Future<void> _confirmCancel(Message message) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          message.status == TransferStatus.readyToReceive
              ? 'Decline this file?'
              : 'Cancel this transfer?',
        ),
        content: Text(
          message.status == TransferStatus.readyToReceive
              ? 'The sender will need to offer ${message.fileName} again.'
              : 'The current transfer of ${message.fileName} will stop. A retry starts from the beginning.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              message.status == TransferStatus.readyToReceive
                  ? 'Decline'
                  : 'Cancel transfer',
            ),
          ),
        ],
      ),
    );
    if (confirm == true) LanService.instance.cancel(message.id);
  }

  /// Opens the chat information screen. Refreshes when history was cleared.
  Future<void> _openChatInfo() async {
    final cleared = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ChatInfoScreen(
          contactName: widget.contactName,
          contactInitials: widget.contactInitials,
          isNearby:
              ConversationStore.devices
                  .where((device) => device.id == _conversationId)
                  .firstOrNull
                  ?.isAvailable ??
              false,
          conversationId: widget.conversationId,
        ),
      ),
    );
    if (cleared == true) {
      setState(() {}); // _messages was cleared in place by Chat info
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);
    final connected =
        ConversationStore.devices
            .where((device) => device.id == _conversationId)
            .firstOrNull
            ?.isAvailable ??
        false;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            // ── Chat header ──────────────────────────────────────────────
            _ChatHeader(
              name: widget.contactName,
              initials: widget.contactInitials,
              isNearby: connected,
              checking:
                  ConversationStore.availabilityFor(_conversationId) ==
                  PeerAvailability.checking,
              mutedColor: mutedColor,
              onOpenInfo: _openChatInfo,
            ),

            // ── Message history ──────────────────────────────────────────
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 17,
                ),
                itemCount: _messages.length + 1, // +1 for date pill
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 15),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _DatePill(label: 'Today', mutedColor: mutedColor);
                  }
                  final msg = _messages[index - 1];
                  return _BubbleLine(
                    message: msg,
                    mutedColor: mutedColor,
                    onRetry: () => _actOnMessage(msg),
                    onForward: () => _openForward(msg),
                    onCancel: () => _confirmCancel(msg),
                    onExportOrShare: () => _exportOrShare(msg),
                  );
                },
              ),
            ),

            // ── Composer ─────────────────────────────────────────────────
            Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: colorScheme.outlineVariant,
                    width: 0.8,
                  ),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  // Attach button
                  Expanded(
                    child: GestureDetector(
                      onTap: _openAttachmentSheet,
                      child: Container(
                        height: 49,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.attach_file,
                              size: 22,
                              color: mutedColor,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Select files',
                              style: TextStyle(fontSize: 14, color: mutedColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Send button
                  Container(
                    width: 49,
                    height: 49,
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.send,
                      size: 22,
                      color: colorScheme.onPrimary,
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

// ── Chat header ────────────────────────────────────────────────────────────────

class _ChatHeader extends StatelessWidget {
  final String name;
  final String initials;
  final bool isNearby;
  final bool checking;
  final Color mutedColor;
  final VoidCallback onOpenInfo;

  const _ChatHeader({
    required this.name,
    required this.initials,
    required this.isNearby,
    required this.checking,
    required this.mutedColor,
    required this.onOpenInfo,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(15, 11, 15, 14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colorScheme.outlineVariant, width: 0.8),
        ),
      ),
      child: Row(
        children: [
          // Back button
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: Icon(Icons.chevron_left, color: colorScheme.onSurface),
              onPressed: () => Navigator.of(context).maybePop(),
              tooltip: 'Back',
            ),
          ),
          const SizedBox(width: 9),

          // Avatar + name block: tapping opens Chat info
          Expanded(
            child: Tooltip(
              message: 'Open chat info',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOpenInfo,
                child: Row(
                  children: [
                    SizedBox(
                      width: 43,
                      height: 43,
                      child: Stack(
                        children: [
                          Container(
                            width: 43,
                            height: 43,
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              initials,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (isNearby)
                            Positioned(
                              right: 0,
                              bottom: 1,
                              child: Container(
                                width: 11,
                                height: 11,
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
                    const SizedBox(width: 9),

                    // Name + status
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                isNearby ? Icons.wifi : Icons.wifi_off,
                                size: 14,
                                color: colorScheme.onSurface,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  checking
                                      ? 'Checking connection...'
                                      : isNearby
                                      ? 'Connected · Same network'
                                      : 'Disconnected',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Options
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_vert, color: colorScheme.onSurface),
              onPressed: onOpenInfo,
              tooltip: 'Chat information',
            ),
          ),
        ],
      ),
    );
  }
}

// ── Date pill ──────────────────────────────────────────────────────────────────

class _DatePill extends StatelessWidget {
  final String label;
  final Color mutedColor;

  const _DatePill({required this.label, required this.mutedColor});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Align(
      alignment: Alignment.center,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(label, style: TextStyle(fontSize: 11, color: mutedColor)),
      ),
    );
  }
}

// ── Bubble line ────────────────────────────────────────────────────────────────

class _BubbleLine extends StatelessWidget {
  final Message message;
  final Color mutedColor;
  final VoidCallback onRetry;
  final VoidCallback onForward;
  final VoidCallback onCancel;
  final VoidCallback onExportOrShare;

  const _BubbleLine({
    required this.message,
    required this.mutedColor,
    required this.onRetry,
    required this.onForward,
    required this.onCancel,
    required this.onExportOrShare,
  });

  @override
  Widget build(BuildContext context) {
    if (message.isOutgoing) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Forward button (left of delivered outgoing bubbles)
          if (message.status == TransferStatus.delivered)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: IconButton(
                iconSize: 21,
                icon: Icon(Icons.shortcut, color: mutedColor),
                onPressed: onForward,
                tooltip: 'Forward file',
              ),
            ),
          Flexible(
            child: _FileBubble(
              message: message,
              mutedColor: mutedColor,
              onRetry: onRetry,
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        Flexible(
          child: _FileBubble(
            message: message,
            mutedColor: mutedColor,
            onRetry: onRetry,
          ),
        ),
        if (message.status == TransferStatus.readyToReceive)
          IconButton(
            onPressed: onCancel,
            icon: const Icon(Icons.close),
            tooltip: 'Decline file',
          ),
        if (message.status == TransferStatus.received)
          IconButton(
            onPressed: onForward,
            icon: const Icon(Icons.shortcut),
            tooltip: 'Forward file',
          ),
        if (message.status == TransferStatus.received)
          IconButton(
            onPressed: onExportOrShare,
            icon: const Icon(Icons.ios_share),
            tooltip:
                message.localPath != null &&
                    (SharedStorage.isContent(message.localPath!) ||
                        message.localPath!.startsWith('/storage/'))
                ? 'Share file'
                : 'Save to shared storage',
          ),
      ],
    );
  }
}

// ── File bubble ────────────────────────────────────────────────────────────────

class _FileBubble extends StatelessWidget {
  final Message message;
  final Color mutedColor;
  final VoidCallback onRetry;

  const _FileBubble({
    required this.message,
    required this.mutedColor,
    required this.onRetry,
  });

  String get _statusText {
    switch (message.status) {
      case TransferStatus.readyToReceive:
        return 'Ready to receive';
      case TransferStatus.received:
        return 'Received';
      case TransferStatus.sending:
        final pct = (message.progress * 100).toStringAsFixed(0);
        return '${message.isOutgoing ? 'Sending' : 'Receiving'} · $pct%';
      case TransferStatus.delivered:
        return 'Delivered';
      case TransferStatus.failed:
        return message.isOutgoing
            ? 'Failed · Retry available'
            : 'Transfer failed';
      case TransferStatus.interrupted:
        return 'Interrupted';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isOut = message.isOutgoing;

    // Bubble colors: outgoing = tinted accent, incoming = surface container
    final bubbleColor = isOut
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerHighest;
    final onBubble = isOut
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurface;

    // Orange-ish file icon color
    final fileIconColor = colorScheme.onSurface;
    final statusIcon = switch (message.status) {
      TransferStatus.readyToReceive => Icons.download_outlined,
      TransferStatus.sending => Icons.sync,
      TransferStatus.failed ||
      TransferStatus.interrupted => Icons.error_outline,
      TransferStatus.received ||
      TransferStatus.delivered => Icons.check_circle_outline,
    };

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 285),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: isOut
                ? const Radius.circular(15)
                : const Radius.circular(4),
            topRight: isOut
                ? const Radius.circular(4)
                : const Radius.circular(15),
            bottomLeft: const Radius.circular(15),
            bottomRight: const Radius.circular(15),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // File content row
            Row(
              children: [
                // File icon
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
                        color: fileIconColor,
                      ),
                      Text(
                        message.fileExt,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: fileIconColor,
                          letterSpacing: 0.25,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // File name + size
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: onBubble,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${message.fileSize} · ${message.fileExt}',
                        style: TextStyle(fontSize: 11, color: mutedColor),
                      ),
                    ],
                  ),
                ),

                // Action icon
                _ActionIcon(
                  message: message,
                  mutedColor: mutedColor,
                  onRetry: onRetry,
                ),
              ],
            ),

            // Progress bar (only while sending)
            if (message.status == TransferStatus.sending) ...[
              const SizedBox(height: 13),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: message.progress,
                  semanticsLabel:
                      '${message.isOutgoing ? 'Sending' : 'Receiving'} ${message.fileName}',
                  minHeight: 5,
                  backgroundColor: colorScheme.outlineVariant,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    colorScheme.primary,
                  ),
                ),
              ),
            ],

            // Bubble footer
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(statusIcon, size: 15, color: mutedColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          _statusText,
                          style: TextStyle(fontSize: 11, color: mutedColor),
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Text(
                      message.time,
                      style: TextStyle(fontSize: 10, color: mutedColor),
                    ),
                    if (message.status == TransferStatus.delivered) ...[
                      const SizedBox(width: 5),
                      Icon(
                        Icons.done_all,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (message.status == TransferStatus.failed ||
                message.status == TransferStatus.interrupted)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  LanService.instance.failureReason(message.id) ??
                      (message.isOutgoing
                          ? 'Check the connection and local file, then retry.'
                          : 'The request ended or the connection was lost. Ask the sender to retry.'),
                  style: TextStyle(fontSize: 12, color: onBubble),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Action icon (download / cancel / retry) ────────────────────────────────────

class _ActionIcon extends StatelessWidget {
  final Message message;
  final Color mutedColor;
  final VoidCallback onRetry;

  const _ActionIcon({
    required this.message,
    required this.mutedColor,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    switch (message.status) {
      case TransferStatus.readyToReceive:
        return IconButton(
          icon: Icon(
            Icons.download_outlined,
            size: 18,
            color: message.isOutgoing
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurface,
          ),
          onPressed: onRetry,
          tooltip: 'Accept file',
        );
      case TransferStatus.sending:
        return IconButton(
          icon: Icon(Icons.close, size: 18, color: mutedColor),
          onPressed: onRetry,
          tooltip: 'Cancel transfer',
        );
      case TransferStatus.failed:
      case TransferStatus.interrupted:
        return IconButton(
          icon: Icon(
            Icons.refresh,
            size: 18,
            color: message.isOutgoing
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurface,
          ),
          onPressed: message.isOutgoing ? onRetry : null,
          tooltip: 'Retry transfer',
        );
      case TransferStatus.received:
      case TransferStatus.delivered:
        return IconButton(
          onPressed: onRetry,
          icon: const Icon(Icons.open_in_new),
          tooltip: 'Open file',
        );
    }
  }
}

// ── Attachment sheet (Sprint 8) ────────────────────────────────────────────────

class _AttachmentSheet extends StatelessWidget {
  final void Function(String category) onCategorySelected;

  const _AttachmentSheet({required this.onCategorySelected});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final categories = [
      _Category('Photos', Icons.image_outlined, false),
      _Category('Videos', Icons.play_circle_outline, true),
      _Category('Documents', Icons.insert_drive_file_outlined, false),
      _Category('Audio', Icons.music_note_outlined, true),
      _Category('Apps (APKs)', Icons.android_outlined, false),
      _Category('Other files', Icons.folder_outlined, true),
    ];

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 25,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Grab handle
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(6),
              ),
            ),

            // Header
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Share files',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: colorScheme.onSurface),
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Close attachment menu',
                ),
              ],
            ),
            const SizedBox(height: 4),

            // 3-column grid of category buttons
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 20,
              crossAxisSpacing: 10,
              childAspectRatio:
                  0.9 /
                  MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: categories.map((cat) {
                final iconBg = cat.isAlt
                    ? colorScheme.secondary
                    : colorScheme.primary;
                final iconFg = cat.isAlt
                    ? colorScheme.onSecondary
                    : colorScheme.onPrimary;

                return InkWell(
                  onTap: () => onCategorySelected(cat.label),
                  child: Column(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: iconBg,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Icon(cat.icon, size: 27, color: iconFg),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        cat.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),

            // Safe area bottom padding
            SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
          ],
        ),
      ),
    );
  }
}

class _Category {
  final String label;
  final IconData icon;
  final bool isAlt; // true → secondary color, false → primary

  const _Category(this.label, this.icon, this.isAlt);
}
