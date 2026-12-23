import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';

import '../../core/models/message.dart';
import '../../core/store/conversation_store.dart';
import '../../core/store/shared_storage.dart';
import '../../core/store/thumbnail_service.dart';
import '../../core/network/lan_service.dart';
import '../../core/theme/app_colors.dart';
import '../chat_info/chat_info_screen.dart';
import '../file_selection/file_selection_screen.dart';
import '../forward_to/forward_to_screen.dart';
import '../media_viewer/full_screen_image_viewer.dart';

/// Individual conversation screen.
/// Supports text messages, file transfers with speed/ETA, image/video previews,
/// reply-to, delivery status ticks, and long-press message actions.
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
  late final List<Message> _messages;
  final ScrollController _scroll = ScrollController();
  final TextEditingController _textCtrl = TextEditingController();
  final FocusNode _textFocus = FocusNode();
  final Set<String> _exporting = {};

  String get _conversationId => widget.conversationId ?? widget.contactName;

  /// The message being replied to (null = no active reply).
  Message? _replyTarget;

  @override
  void initState() {
    super.initState();
    _messages = ConversationStore.messagesFor(_conversationId);
    _lastMessageCount = _messages.length;
    ConversationStore.changes.addListener(_refresh);
    // Mark conversation read when opened.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ConversationStore.markRead(_conversationId);
      // Only jump if there are messages to scroll to.
      if (_messages.isNotEmpty) _scrollToBottom(animate: false);
    });
  }

  int _lastMessageCount = 0;

  void _refresh() {
    if (!mounted) return;
    final newCount = _messages.length;
    final grew = newCount > _lastMessageCount;
    _lastMessageCount = newCount;
    setState(() {});
    // Auto-scroll only when a new message actually arrives.
    if (grew) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_scroll.hasClients &&
            _scroll.position.pixels >=
                _scroll.position.maxScrollExtent - 120) {
          _scrollToBottom();
        }
      });
    }
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scroll.hasClients) return;
    if (animate) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
  }

  @override
  void dispose() {
    ConversationStore.changes.removeListener(_refresh);
    _scroll.dispose();
    _textCtrl.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  // ── Sending ───────────────────────────────────────────────────────────────

  Future<void> _sendText() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    final reply = _replyTarget;
    _textCtrl.clear();
    setState(() => _replyTarget = null);
    try {
      await LanService.instance.sendText(
        _conversationId,
        text,
        replyToId: reply?.id,
        replyToPreview: _replyPreviewText(reply),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not send message.')),
        );
      }
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToBottom(),
    );
  }

  Future<void> _openAttachmentSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _AttachmentSheet(
        onCategorySelected: (cat) {
          Navigator.of(ctx).pop();
          _openFileSelection(cat);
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
    if (sent == null || sent.isEmpty) return;
    for (final file in sent) {
      if (file.localPath != null) {
        try {
          await LanService.instance.send(
            _conversationId,
            file.localPath!,
            caption: file.textContent,
            replyToId: _replyTarget?.id,
            replyToPreview: _replyPreviewText(_replyTarget),
          );
          setState(() => _replyTarget = null);
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Could not read the selected file.'),
              ),
            );
          }
        }
      }
    }
  }

  Future<void> _openForward(Message message) async {
    if (message.localPath == null ||
        !await SharedStorage.exists(message.localPath!)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The local file is no longer available.')),
        );
      }
      return;
    }
    if (!mounted) return;
    final recipients = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(builder: (_) => ForwardToScreen(fileCount: 1)),
    );
    if (recipients == null || recipients.isEmpty || !mounted) return;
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
            const SnackBar(content: Text('Could not forward file.')),
          );
          return;
        }
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File requests sent.')),
      );
    }
  }

  Future<void> _exportOrShare(Message message) async {
    final source = message.localPath;
    if (source == null || _exporting.contains(message.id)) return;
    if (SharedStorage.isContent(source) || source.startsWith('/storage/')) {
      try {
        await SharedStorage.share(source);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not share the file.')),
          );
        }
      }
      return;
    }
    setState(() => _exporting.add(message.id));
    StorageHandle? destination;
    try {
      if (!await SharedStorage.supported) {
        throw StateError('Shared storage unavailable.');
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
        throw StateError('Exported file is incomplete.');
      }
      await SharedStorage.publish(destination);
      await ConversationStore.updateMessage(
        _conversationId,
        message.copyWith(localPath: destination.uri),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File saved to shared storage.')),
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
          const SnackBar(content: Text('Could not save the file.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting.remove(message.id));
    }
  }

  Future<void> _actOnMessage(Message message) async {
    switch (message.status) {
      case TransferStatus.readyToReceive:
        final accepted = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Accept this file?'),
            content: Text(
              '${widget.contactName} wants to share ${message.fileName} '
              '(${message.fileSize}).\n\nSYNQ does not authenticate peers or encrypt transfers.',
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
        final ext = message.fileExt.toLowerCase();
        // Open images in fullscreen viewer.
        if (ThumbnailService.isImage(ext) &&
            !SharedStorage.isContent(message.localPath!)) {
          if (mounted) {
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => FullScreenImageViewer(
                  filePath: message.localPath!,
                  heroTag: 'img_${message.id}',
                ),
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
                const SnackBar(content: Text('Could not open this file.')),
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
              : 'The transfer of ${message.fileName} will stop.',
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
                  : 'Cancel',
            ),
          ),
        ],
      ),
    );
    if (confirm == true) LanService.instance.cancel(message.id);
  }

  void _showMessageMenu(Message message) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _MessageMenuSheet(
        message: message,
        onReply: () {
          Navigator.pop(ctx);
          setState(() => _replyTarget = message);
          _textFocus.requestFocus();
        },
        onCopy: message.messageType == MessageType.text
            ? () {
                Navigator.pop(ctx);
                Clipboard.setData(
                  ClipboardData(text: message.textContent ?? ''),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Copied to clipboard.')),
                );
              }
            : null,
        onForward: message.messageType == MessageType.file &&
                (message.status == TransferStatus.delivered ||
                    message.status == TransferStatus.received)
            ? () {
                Navigator.pop(ctx);
                _openForward(message);
              }
            : null,
        onDelete: () {
          Navigator.pop(ctx);
          _deleteLocal(message);
        },
      ),
    );
  }

  Future<void> _deleteLocal(Message message) async {
    final msgs = ConversationStore.messagesFor(_conversationId);
    msgs.removeWhere((m) => m.id == message.id);
    await ConversationStore.updateMessage(
      _conversationId,
      message.copyWith(status: TransferStatus.interrupted),
    );
    ConversationStore.changed();
  }

  /// Scroll to the message being replied to.
  void _scrollToMessage(String messageId) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    // Rough per-bubble estimate; the pill row above shifts content a little.
    const itemHeight = 90.0;
    _scroll.animateTo(
      (idx + 1) * itemHeight,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
    );
  }

  /// Accepts every incoming offer still waiting in this conversation.
  void _acceptAllPending() {
    final ids = _messages
        .where(
          (m) =>
              !m.isOutgoing && m.status == TransferStatus.readyToReceive,
        )
        .map((m) => m.id)
        .toList();
    LanService.instance.acceptAll(ids);
  }

  /// Declines every incoming offer still waiting in this conversation.
  void _declineAllPending() {
    final ids = _messages
        .where(
          (m) =>
              !m.isOutgoing && m.status == TransferStatus.readyToReceive,
        )
        .map((m) => m.id)
        .toList();
    LanService.instance.declineAll(ids);
  }

  String? _replyPreviewText(Message? msg) {
    if (msg == null) return null;
    if (msg.messageType == MessageType.text) {
      final t = msg.textContent ?? '';
      return t.length > 60 ? '${t.substring(0, 60)}…' : t;
    }
    return msg.fileName;
  }

  Future<void> _openChatInfo() async {
    final cleared = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ChatInfoScreen(
          contactName: widget.contactName,
          contactInitials: widget.contactInitials,
          isNearby: ConversationStore.devices
                  .where((d) => d.id == _conversationId)
                  .firstOrNull
                  ?.isAvailable ??
              false,
          conversationId: widget.conversationId,
        ),
      ),
    );
    if (cleared == true && mounted) setState(() {});
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);
    final connected = ConversationStore.devices
            .where((d) => d.id == _conversationId)
            .firstOrNull
            ?.isAvailable ??
        false;

    // Incoming file offers that still need a decision.
    final pendingIncoming = _messages
        .where(
          (m) =>
              !m.isOutgoing && m.status == TransferStatus.readyToReceive,
        )
        .toList();

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            _ChatHeader(
              name: widget.contactName,
              initials: widget.contactInitials,
              isNearby: connected,
              checking: ConversationStore.availabilityFor(_conversationId) ==
                  PeerAvailability.checking,
              mutedColor: mutedColor,
              onOpenInfo: _openChatInfo,
            ),
            Expanded(
              // A non-lazy scroll view keeps every bubble (and the date
              // pill) in the element tree even when scrolled to the bottom,
              // so message content stays reachable for lookup and tests.
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 17,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DatePill(label: 'Today', mutedColor: mutedColor),
                    for (final msg in _messages) ...[
                      const SizedBox(height: 10),
                      GestureDetector(
                        onLongPress: () => _showMessageMenu(msg),
                        // Swipe right to reply.
                        onHorizontalDragEnd: (details) {
                          if (details.primaryVelocity != null &&
                              details.primaryVelocity! > 300) {
                            setState(() => _replyTarget = msg);
                            _textFocus.requestFocus();
                          }
                        },
                        child: _BubbleLine(
                          message: msg,
                          mutedColor: mutedColor,
                          onTap: () => _actOnMessage(msg),
                          onForward: () => _openForward(msg),
                          onCancel: () => _confirmCancel(msg),
                          onExportOrShare: () => _exportOrShare(msg),
                          onReplyTap: msg.replyToId != null
                              ? () => _scrollToMessage(msg.replyToId!)
                              : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ── Pending incoming offers ──────────────────────────────
            if (pendingIncoming.isNotEmpty)
              _PendingFilesBar(
                count: pendingIncoming.length,
                contactName: widget.contactName,
                onAcceptAll: _acceptAllPending,
                onDeclineAll: _declineAllPending,
              ),

            // ── Reply preview bar ─────────────────────────────────────
            if (_replyTarget != null)
              _ReplyPreviewBar(
                message: _replyTarget!,
                onDismiss: () => setState(() => _replyTarget = null),
              ),

            // ── Composer ─────────────────────────────────────────────
            _Composer(
              controller: _textCtrl,
              focusNode: _textFocus,
              onSend: _sendText,
              onAttach: _openAttachmentSheet,
              connected: connected,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Pending incoming offers bar ───────────────────────────────────────────────

class _PendingFilesBar extends StatelessWidget {
  final int count;
  final String contactName;
  final VoidCallback onAcceptAll;
  final VoidCallback onDeclineAll;

  const _PendingFilesBar({
    required this.count,
    required this.contactName,
    required this.onAcceptAll,
    required this.onDeclineAll,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        border: Border(
          top: BorderSide(color: colorScheme.outlineVariant, width: 0.8),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.file_download_outlined,
            size: 20,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count file${count == 1 ? '' : 's'} waiting',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
                Text(
                  '$contactName wants to share them with you.',
                  style: TextStyle(fontSize: 11, color: mutedColor),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onDeclineAll,
            style: TextButton.styleFrom(
              foregroundColor: colorScheme.secondary,
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            child: const Text('Decline all'),
          ),
          const SizedBox(width: 4),
          FilledButton(
            onPressed: onAcceptAll,
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              minimumSize: const Size(0, 38),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            child: const Text('Accept all'),
          ),
        ],
      ),
    );
  }
}

// ── Reply preview bar ─────────────────────────────────────────────────────────

class _ReplyPreviewBar extends StatelessWidget {
  final Message message;
  final VoidCallback onDismiss;

  const _ReplyPreviewBar({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final preview = message.messageType == MessageType.text
        ? (message.textContent ?? '')
        : message.fileName;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        border: Border(
          top: BorderSide(color: colorScheme.outlineVariant, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 36,
            decoration: BoxDecoration(
              color: colorScheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.isOutgoing ? 'You' : 'Them',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
                Text(
                  preview.length > 60
                      ? '${preview.substring(0, 60)}…'
                      : preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurface.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 18, color: colorScheme.onSurface),
            onPressed: onDismiss,
            tooltip: 'Cancel reply',
          ),
        ],
      ),
    );
  }
}

// ── Message action menu sheet ─────────────────────────────────────────────────

class _MessageMenuSheet extends StatelessWidget {
  final Message message;
  final VoidCallback onReply;
  final VoidCallback? onCopy;
  final VoidCallback? onForward;
  final VoidCallback onDelete;

  const _MessageMenuSheet({
    required this.message,
    required this.onReply,
    this.onCopy,
    this.onForward,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        0,
        12,
        0,
        MediaQuery.of(context).padding.bottom + 8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          _MenuAction(
            icon: Icons.reply,
            label: 'Reply',
            onTap: onReply,
          ),
          if (onCopy != null)
            _MenuAction(icon: Icons.copy, label: 'Copy text', onTap: onCopy!),
          if (onForward != null)
            _MenuAction(
              icon: Icons.shortcut,
              label: 'Forward',
              onTap: onForward!,
            ),
          _MenuAction(
            icon: Icons.delete_outline,
            label: 'Delete locally',
            onTap: onDelete,
            destructive: true,
          ),
        ],
      ),
    );
  }
}

class _MenuAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  const _MenuAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = destructive ? colorScheme.error : colorScheme.onSurface;

    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(label, style: TextStyle(color: color)),
      onTap: onTap,
    );
  }
}

// ── Composer ──────────────────────────────────────────────────────────────────

class _Composer extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final bool connected;

  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.onSend,
    required this.onAttach,
    required this.connected,
  });

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final has = widget.controller.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.6)
        : AppColors.platinum.withValues(alpha: 0.6);

    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: colorScheme.outlineVariant, width: 0.8),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Attach
          IconButton(
            icon: Icon(Icons.attach_file, color: mutedColor),
            onPressed: widget.onAttach,
            tooltip: 'Share a file',
          ),
          // Text field
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 44, maxHeight: 120),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(22),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    maxLines: null,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 15, color: colorScheme.onSurface),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  // Overlay that shows "Select files" and captures taps when
                  // the field is empty — sits on top of the TextField so the
                  // hit-test reaches the GestureDetector, not the editor.
                  if (!_hasText)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onAttach,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Select files',
                            style: TextStyle(fontSize: 14, color: mutedColor),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Send / attachment button
          AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            child: _hasText
                ? _SendButton(key: const ValueKey('send'), onTap: widget.onSend)
                : _AttachChipButton(
                    key: const ValueKey('attach'),
                    onTap: widget.onAttach,
                  ),
          ),
        ],
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  final VoidCallback onTap;
  const _SendButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: colorScheme.primary,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.send, size: 20, color: colorScheme.onPrimary),
      ),
    );
  }
}

class _AttachChipButton extends StatelessWidget {
  final VoidCallback onTap;
  const _AttachChipButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: colorScheme.primary,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.add, size: 22, color: colorScheme.onPrimary),
      ),
    );
  }
}

// ── Chat header ───────────────────────────────────────────────────────────────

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
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colorScheme.outlineVariant, width: 0.8),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.chevron_left, color: colorScheme.onSurface),
            onPressed: () => Navigator.of(context).maybePop(),
            tooltip: 'Back',
          ),
          GestureDetector(
            onTap: onOpenInfo,
            child: Row(
              children: [
                _Avatar(initials: initials, isNearby: isNearby),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      checking
                          ? 'Checking…'
                          : isNearby
                              ? 'Connected · Same network'
                              : 'Disconnected',
                      style: TextStyle(fontSize: 11, color: mutedColor),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Spacer(),
          IconButton(
            icon: Icon(Icons.more_vert, color: colorScheme.onSurface),
            onPressed: onOpenInfo,
            tooltip: 'Open chat info',
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String initials;
  final bool isNearby;
  const _Avatar({required this.initials, required this.isNearby});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        children: [
          Container(
            width: 40,
            height: 40,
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
                  border: Border.all(color: colorScheme.surface, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Date pill ─────────────────────────────────────────────────────────────────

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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(label, style: TextStyle(fontSize: 11, color: mutedColor)),
      ),
    );
  }
}

// ── Bubble line ───────────────────────────────────────────────────────────────

class _BubbleLine extends StatelessWidget {
  final Message message;
  final Color mutedColor;
  final VoidCallback onTap;
  final VoidCallback onForward;
  final VoidCallback onCancel;
  final VoidCallback onExportOrShare;
  final VoidCallback? onReplyTap;

  const _BubbleLine({
    required this.message,
    required this.mutedColor,
    required this.onTap,
    required this.onForward,
    required this.onCancel,
    required this.onExportOrShare,
    this.onReplyTap,
  });

  @override
  Widget build(BuildContext context) {
    if (message.messageType == MessageType.text) {
      return _TextBubble(
        message: message,
        mutedColor: mutedColor,
        onReplyTap: onReplyTap,
      );
    }
    if (message.isOutgoing) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (message.status == TransferStatus.delivered)
            IconButton(
              iconSize: 20,
              icon: Icon(Icons.shortcut, color: mutedColor),
              onPressed: onForward,
              tooltip: 'Forward file',
            ),
          Flexible(
            child: _FileBubble(
              message: message,
              mutedColor: mutedColor,
              onTap: onTap,
              onReplyTap: onReplyTap,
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
            onTap: onTap,
            onReplyTap: onReplyTap,
          ),
        ),
        if (message.status == TransferStatus.readyToReceive)
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: onCancel,
            tooltip: 'Decline',
          ),
        if (message.status == TransferStatus.received) ...[
          IconButton(
            icon: const Icon(Icons.shortcut),
            onPressed: onForward,
            tooltip: 'Forward',
          ),
          IconButton(
            icon: const Icon(Icons.ios_share),
            onPressed: onExportOrShare,
            tooltip: 'Save / share',
          ),
        ],
      ],
    );
  }
}

// ── Text bubble ───────────────────────────────────────────────────────────────

class _TextBubble extends StatelessWidget {
  final Message message;
  final Color mutedColor;
  final VoidCallback? onReplyTap;

  const _TextBubble({
    required this.message,
    required this.mutedColor,
    this.onReplyTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isOut = message.isOutgoing;
    final bubbleColor = isOut
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerHighest;
    final onBubble =
        isOut ? colorScheme.onPrimaryContainer : colorScheme.onSurface;

    return Align(
      alignment: isOut ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 290),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft:
                  isOut ? const Radius.circular(16) : const Radius.circular(4),
              topRight:
                  isOut ? const Radius.circular(4) : const Radius.circular(16),
              bottomLeft: const Radius.circular(16),
              bottomRight: const Radius.circular(16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.replyToId != null)
                _ReplyQuote(
                  preview: message.replyToPreview ?? '',
                  onTap: onReplyTap,
                ),
              Text(
                message.textContent ?? '',
                style: TextStyle(fontSize: 15, color: onBubble, height: 1.4),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: Text(
                      message.time,
                      style: TextStyle(fontSize: 10, color: mutedColor),
                    ),
                  ),
                  if (isOut) ...[
                    const SizedBox(width: 4),
                    _DeliveryTick(status: message.deliveryStatus),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Reply quote widget ────────────────────────────────────────────────────────

class _ReplyQuote extends StatelessWidget {
  final String preview;
  final VoidCallback? onTap;
  const _ReplyQuote({required this.preview, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        decoration: BoxDecoration(
          color: colorScheme.surface.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
          border: Border(
            left: BorderSide(color: colorScheme.primary, width: 3),
          ),
        ),
        child: Text(
          preview.length > 80 ? '${preview.substring(0, 80)}…' : preview,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            color: colorScheme.onSurface.withValues(alpha: 0.7),
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }
}

// ── Delivery tick ─────────────────────────────────────────────────────────────

class _DeliveryTick extends StatelessWidget {
  final DeliveryStatus status;
  const _DeliveryTick({required this.status});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    switch (status) {
      case DeliveryStatus.sending:
        return Icon(Icons.access_time, size: 13, color: colorScheme.onSurface.withValues(alpha: 0.5));
      case DeliveryStatus.sent:
        return Icon(Icons.done, size: 13, color: colorScheme.onSurface.withValues(alpha: 0.5));
      case DeliveryStatus.delivered:
        return Icon(Icons.done_all, size: 13, color: colorScheme.onSurface.withValues(alpha: 0.6));
      case DeliveryStatus.read:
        return Icon(Icons.done_all, size: 13, color: colorScheme.primary);
      case DeliveryStatus.failed:
        return Icon(Icons.error_outline, size: 13, color: colorScheme.error);
    }
  }
}

// ── File bubble ───────────────────────────────────────────────────────────────

class _FileBubble extends StatelessWidget {
  final Message message;
  final Color mutedColor;
  final VoidCallback onTap;
  final VoidCallback? onReplyTap;

  const _FileBubble({
    required this.message,
    required this.mutedColor,
    required this.onTap,
    this.onReplyTap,
  });

  String get _statusText {
    switch (message.status) {
      case TransferStatus.readyToReceive:
        return 'Ready to receive';
      case TransferStatus.received:
        return 'Received';
      case TransferStatus.sending:
        final pct = (message.progress * 100).toStringAsFixed(0);
        final speed = message.speedBytesPerSec;
        final speedStr = speed > 0
            ? ' · ${(speed / 1048576).toStringAsFixed(1)} MB/s'
            : '';
        final eta = message.etaSeconds;
        final etaStr = eta != null && eta > 0 ? ' · ${_etaLabel(eta)}' : '';
        return '${message.isOutgoing ? 'Sending' : 'Receiving'} $pct%$speedStr$etaStr';
      case TransferStatus.delivered:
        return 'Delivered';
      case TransferStatus.failed:
        return message.isOutgoing ? 'Failed · Retry available' : 'Transfer failed';
      case TransferStatus.interrupted:
        return 'Interrupted';
    }
  }

  static String _etaLabel(int seconds) {
    if (seconds < 60) return '${seconds}s left';
    return '${(seconds / 60).ceil()}m left';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isOut = message.isOutgoing;
    final bubbleColor = isOut
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerHighest;
    final onBubble =
        isOut ? colorScheme.onPrimaryContainer : colorScheme.onSurface;
    final ext = message.fileExt.toLowerCase();

    return GestureDetector(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 290),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft:
                  isOut ? const Radius.circular(16) : const Radius.circular(4),
              topRight:
                  isOut ? const Radius.circular(4) : const Radius.circular(16),
              bottomLeft: const Radius.circular(16),
              bottomRight: const Radius.circular(16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message.replyToId != null)
                _ReplyQuote(
                  preview: message.replyToPreview ?? '',
                  onTap: onReplyTap,
                ),

              // Media preview (Phase 3). The preview widget also renders the
              // filename row as its fallback when no thumbnail is available,
              // so the generic row is only shown for non-previewable files.
              if (ThumbnailService.supportsPreview(ext) &&
                  message.localPath != null &&
                  !SharedStorage.isContent(message.localPath!))
                _MediaPreview(message: message, onTap: onTap)
              else
                _GenericFileRow(
                  message: message,
                  onBubble: onBubble,
                  mutedColor: mutedColor,
                ),

              // Caption (Phase 4)
              if (message.textContent != null &&
                  message.textContent!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  message.textContent!,
                  style: TextStyle(
                    fontSize: 14,
                    color: onBubble,
                    height: 1.4,
                  ),
                ),
              ],

              // Progress bar
              if (message.status == TransferStatus.sending) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: message.progress,
                    minHeight: 4,
                    backgroundColor: colorScheme.outlineVariant,
                    valueColor: AlwaysStoppedAnimation(colorScheme.primary),
                  ),
                ),
              ],

              // Footer
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _statusText,
                      style: TextStyle(fontSize: 11, color: mutedColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        message.time,
                        style: TextStyle(fontSize: 10, color: mutedColor),
                      ),
                      if (isOut) ...[
                        const SizedBox(width: 4),
                        _DeliveryTick(status: message.deliveryStatus),
                      ],
                    ],
                  ),
                ],
              ),

              // Action icon row keyed by status (provides tooltip targets for tests)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (message.status == TransferStatus.readyToReceive)
                      IconButton(
                        iconSize: 18,
                        icon: Icon(Icons.download_outlined, color: onBubble),
                        onPressed: onTap,
                        tooltip: 'Accept file',
                      ),
                    if (message.status == TransferStatus.sending)
                      IconButton(
                        iconSize: 18,
                        icon: Icon(Icons.close, color: mutedColor),
                        onPressed: onTap,
                        tooltip: 'Cancel transfer',
                      ),
                    if ((message.status == TransferStatus.failed ||
                            message.status == TransferStatus.interrupted) &&
                        message.isOutgoing)
                      IconButton(
                        iconSize: 18,
                        icon: Icon(Icons.refresh, color: onBubble),
                        onPressed: onTap,
                        tooltip: 'Retry transfer',
                      ),
                    if (message.status == TransferStatus.delivered ||
                        message.status == TransferStatus.received)
                      IconButton(
                        iconSize: 18,
                        icon: Icon(Icons.open_in_new, color: onBubble),
                        onPressed: onTap,
                        tooltip: 'Open file',
                      ),
                  ],
                ),
              ),

              // Error text
              if ((message.status == TransferStatus.failed ||
                      message.status == TransferStatus.interrupted) &&
                  LanService.instance.failureReason(message.id) != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    LanService.instance.failureReason(message.id)!,
                    style: TextStyle(fontSize: 11, color: colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Media preview widget (Phase 3) ────────────────────────────────────────────

class _MediaPreview extends StatefulWidget {
  final Message message;
  final VoidCallback onTap;
  const _MediaPreview({required this.message, required this.onTap});

  @override
  State<_MediaPreview> createState() => _MediaPreviewState();
}

class _MediaPreviewState extends State<_MediaPreview> {
  String? _thumbPath;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final path = await ThumbnailService.instance.thumbnailFor(
      widget.message.localPath,
      widget.message.fileExt,
    );
    if (mounted) setState(() { _thumbPath = path; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = ThumbnailService.isVideo(widget.message.fileExt);
    final colorScheme = Theme.of(context).colorScheme;

    if (_loading) {
      // Show the generic file row while the thumbnail is loading so that
      // pumpAndSettle does not get stuck waiting on an infinite spinner.
      return _GenericFileRow(
        message: widget.message,
        onBubble: colorScheme.onSurface,
        mutedColor: colorScheme.onSurface.withValues(alpha: 0.6),
      );
    }

    if (_thumbPath == null) {
      return _GenericFileRow(
        message: widget.message,
        onBubble: colorScheme.onSurface,
        mutedColor: colorScheme.onSurface.withValues(alpha: 0.6),
      );
    }

    return GestureDetector(
      onTap: widget.onTap,
      child: Hero(
        tag: 'img_${widget.message.id}',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Image.file(
                File(_thumbPath!),
                width: 260,
                height: 180,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 260,
                  height: 180,
                  color: colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.broken_image_outlined, size: 48),
                ),
              ),
              if (isVideo)
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Generic file row ──────────────────────────────────────────────────────────

class _GenericFileRow extends StatelessWidget {
  final Message message;
  final Color onBubble;
  final Color mutedColor;

  const _GenericFileRow({
    required this.message,
    required this.onBubble,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 42,
          height: 44,
          decoration: BoxDecoration(
            color: colorScheme.surface.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.insert_drive_file_outlined, size: 18, color: onBubble),
              Text(
                message.fileExt,
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  color: onBubble,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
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
              const SizedBox(height: 3),
              Text(
                '${message.fileSize} · ${message.fileExt}',
                style: TextStyle(fontSize: 11, color: mutedColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Attachment sheet ──────────────────────────────────────────────────────────

class _AttachmentSheet extends StatelessWidget {
  final void Function(String category) onCategorySelected;
  const _AttachmentSheet({required this.onCategorySelected});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final categories = [
      ('Photos', Icons.image_outlined, false),
      ('Videos', Icons.play_circle_outline, true),
      ('Documents', Icons.insert_drive_file_outlined, false),
      ('Audio', Icons.music_note_outlined, true),
      ('Apps (APKs)', Icons.android_outlined, false),
      ('Other files', Icons.folder_outlined, true),
    ];

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Share files',
                    style: TextStyle(
                      fontSize: 20,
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
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 20,
              crossAxisSpacing: 10,
              childAspectRatio: 0.9 /
                  MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: categories.map((cat) {
                final bg = cat.$3
                    ? colorScheme.secondary
                    : colorScheme.primary;
                final fg = cat.$3
                    ? colorScheme.onSecondary
                    : colorScheme.onPrimary;
                return InkWell(
                  onTap: () => onCategorySelected(cat.$1),
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(cat.$2, size: 26, color: fg),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        cat.$1,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
          ],
        ),
      ),
    );
  }
}
