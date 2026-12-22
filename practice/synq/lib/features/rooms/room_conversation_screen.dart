import 'package:flutter/material.dart';

import '../../core/models/message.dart';
import '../../core/models/room.dart';
import '../../core/models/user_profile.dart';
import '../../core/network/lan_service.dart';
import '../../core/store/conversation_store.dart';
import '../../core/theme/app_colors.dart';
import '../file_selection/file_selection_screen.dart';

/// Group chat / file-share screen for a single Room.
///
/// Messages sent here are delivered to every connected room member via
/// individual [LanService.sendText] / [LanService.send] calls.
class RoomConversationScreen extends StatefulWidget {
  final Room room;
  const RoomConversationScreen({super.key, required this.room});

  @override
  State<RoomConversationScreen> createState() =>
      _RoomConversationScreenState();
}

class _RoomConversationScreenState extends State<RoomConversationScreen> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _textCtrl = TextEditingController();
  // Local in-memory room messages (not persisted across restarts in this sprint).
  final List<_RoomMsg> _messages = [];
  late Room _room;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _room = widget.room;
    _textCtrl.addListener(() {
      final has = _textCtrl.text.trim().isNotEmpty;
      if (has != _hasText) setState(() => _hasText = has);
    });
    ConversationStore.changes.addListener(_refreshRoom);
  }

  void _refreshRoom() {
    if (!mounted) return;
    final updated = ConversationStore.rooms
        .where((r) => r.id == _room.id)
        .firstOrNull;
    if (updated != null) setState(() => _room = updated);
  }

  @override
  void dispose() {
    ConversationStore.changes.removeListener(_refreshRoom);
    _scroll.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  List<String> get _connectedMembers => _room.memberIds
      .where(
        (id) =>
            ConversationStore.availabilityFor(id) == PeerAvailability.connected,
      )
      .toList();

  Future<void> _sendText() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    _textCtrl.clear();

    final now = DateTime.now();
    _addLocalMessage(_RoomMsg(
      senderId: 'me',
      senderName: UserProfile.displayName,
      text: text,
      time: _hhmm(now),
      isOutgoing: true,
    ));

    final members = _connectedMembers;
    if (members.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No connected members in this room.'),
          ),
        );
      }
      return;
    }

    for (final id in members) {
      try {
        await LanService.instance.sendText(
          id,
          '[Room: ${_room.name}] $text',
        );
      } catch (_) {}
    }
  }

  Future<void> _shareFiles() async {
    final selected = await Navigator.of(context).push<List<Message>>(
      MaterialPageRoute(builder: (_) => const FileSelectionScreen()),
    );
    if (selected == null || selected.isEmpty) return;
    final members = _connectedMembers;
    if (members.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No connected members.')),
        );
      }
      return;
    }

    for (final file in selected) {
      if (file.localPath == null) continue;
      _addLocalMessage(_RoomMsg(
        senderId: 'me',
        senderName: UserProfile.displayName,
        text: '📎 ${file.fileName}',
        time: _hhmm(DateTime.now()),
        isOutgoing: true,
      ));
      for (final id in members) {
        try {
          await LanService.instance.send(
            id,
            file.localPath!,
            caption: '[Room: ${_room.name}]',
          );
        } catch (_) {}
      }
    }
  }

  void _addLocalMessage(_RoomMsg msg) {
    setState(() => _messages.add(msg));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _addMember() async {
    final available = ConversationStore.devices
        .where(
          (d) =>
              d.isAvailable && !_room.memberIds.contains(d.id),
        )
        .toList();
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No available devices to add.')),
      );
      return;
    }
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Add member'),
        children: available.map((d) {
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, d.id),
            child: Text(d.name),
          );
        }).toList(),
      ),
    );
    if (selected == null) return;
    final updated = _room.copyWith(
      memberIds: [..._room.memberIds, selected],
    );
    await ConversationStore.updateRoom(updated);
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.7)
        : AppColors.platinum.withValues(alpha: 0.7);
    final connected = _connectedMembers.length;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: colorScheme.outlineVariant,
                    width: 0.8,
                  ),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.chevron_left,
                      color: colorScheme.onSurface,
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: colorScheme.primaryContainer,
                    child: Text(
                      _room.name.isNotEmpty ? _room.name[0].toUpperCase() : 'R',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _room.name,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          '$connected connected · ${_room.memberIds.length + 1} total',
                          style: TextStyle(fontSize: 11, color: mutedColor),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.person_add_outlined, color: colorScheme.onSurface),
                    onPressed: _addMember,
                    tooltip: 'Add member',
                  ),
                ],
              ),
            ),

            // ── Messages ─────────────────────────────────────────────
            Expanded(
              child: _messages.isEmpty
                  ? Center(
                      child: Text(
                        'No messages yet. Say hello!',
                        style: TextStyle(color: mutedColor),
                      ),
                    )
                  : ListView.separated(
                      controller: _scroll,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      itemCount: _messages.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _RoomBubble(
                        msg: _messages[i],
                        mutedColor: mutedColor,
                      ),
                    ),
            ),

            // ── Composer ─────────────────────────────────────────────
            Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: colorScheme.outlineVariant,
                    width: 0.8,
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    icon: Icon(Icons.attach_file, color: mutedColor),
                    onPressed: _shareFiles,
                    tooltip: 'Share files with room',
                  ),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: 44,
                        maxHeight: 110,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: TextField(
                        controller: _textCtrl,
                        maxLines: null,
                        style: TextStyle(
                          fontSize: 15,
                          color: colorScheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Message room',
                          hintStyle: TextStyle(fontSize: 14, color: mutedColor),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: _hasText ? _sendText : _shareFiles,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _hasText ? Icons.send : Icons.add,
                        size: 20,
                        color: colorScheme.onPrimary,
                      ),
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

// ── Room message bubble ───────────────────────────────────────────────────────

class _RoomMsg {
  final String senderId;
  final String senderName;
  final String text;
  final String time;
  final bool isOutgoing;

  const _RoomMsg({
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.time,
    required this.isOutgoing,
  });
}

class _RoomBubble extends StatelessWidget {
  final _RoomMsg msg;
  final Color mutedColor;
  const _RoomBubble({required this.msg, required this.mutedColor});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isOut = msg.isOutgoing;
    final bubbleColor = isOut
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerHighest;
    final onBubble =
        isOut ? colorScheme.onPrimaryContainer : colorScheme.onSurface;

    return Align(
      alignment: isOut ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Column(
          crossAxisAlignment:
              isOut ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!isOut)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 2),
                child: Text(
                  msg.senderName,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: isOut
                      ? const Radius.circular(16)
                      : const Radius.circular(4),
                  topRight: isOut
                      ? const Radius.circular(4)
                      : const Radius.circular(16),
                  bottomLeft: const Radius.circular(16),
                  bottomRight: const Radius.circular(16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    msg.text,
                    style: TextStyle(
                      fontSize: 15,
                      color: onBubble,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    msg.time,
                    style: TextStyle(fontSize: 10, color: mutedColor),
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
