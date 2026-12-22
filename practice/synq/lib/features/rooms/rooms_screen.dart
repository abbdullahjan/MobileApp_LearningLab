import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/models/room.dart';
import '../../core/store/conversation_store.dart';
import '../../core/store/database_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_settings.dart';
import 'room_conversation_screen.dart';

/// Lists all rooms the user has created or joined and allows creating new ones.
class RoomsScreen extends StatefulWidget {
  final ThemeSettings? themeSettings;
  const RoomsScreen({super.key, this.themeSettings});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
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

  Future<void> _createRoom() async {
    final nameCtrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New room'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Room name',
            hintText: 'e.g. Project Alpha',
          ),
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final v = nameCtrl.text.trim();
              if (v.isNotEmpty) Navigator.pop(ctx, v);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (name == null || !mounted) return;

    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();

    final db = DatabaseService.instance;
    final ownerId = db != null
        ? ((await db.profile())['device_id'] as String? ?? 'local')
        : 'local';

    final room = Room(
      id: id,
      name: name,
      ownerId: ownerId,
      memberIds: const [],
      createdAt: DateTime.now(),
    );
    await ConversationStore.addRoom(room);
    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RoomConversationScreen(room: room),
        ),
      );
    }
  }

  Future<void> _leaveRoom(Room room) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(room.isOwner(_currentDeviceId())
            ? 'Delete room?'
            : 'Leave room?'),
        content: Text(
          room.isOwner(_currentDeviceId())
              ? 'This will delete "${room.name}" for everyone.'
              : 'You will leave "${room.name}".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirm == true) await ConversationStore.removeRoom(room.id);
  }

  String _currentDeviceId() => 'local'; // resolved from DB at startup

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);
    final rooms = ConversationStore.rooms;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Header ───────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 10, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Rooms',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.7,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(Icons.add, color: colorScheme.onSurface),
                tooltip: 'Create room',
                onPressed: _createRoom,
              ),
            ],
          ),
        ),

        // ── List ─────────────────────────────────────────────────────────
        Expanded(
          child: rooms.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.group_outlined,
                          size: 64,
                          color: mutedColor,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No rooms yet',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Create a room to share files and messages with multiple devices at once.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: mutedColor),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: _createRoom,
                          icon: const Icon(Icons.add),
                          label: const Text('Create a room'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  itemCount: rooms.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final room = rooms[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colorScheme.primaryContainer,
                        child: Text(
                          room.name.isNotEmpty
                              ? room.name[0].toUpperCase()
                              : 'R',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      title: Text(
                        room.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        '${room.memberIds.length + 1} member${room.memberIds.isEmpty ? '' : 's'}',
                        style: TextStyle(fontSize: 12, color: mutedColor),
                      ),
                      trailing: IconButton(
                        icon: Icon(
                          Icons.exit_to_app,
                          color: mutedColor,
                          size: 20,
                        ),
                        onPressed: () => _leaveRoom(room),
                        tooltip: room.isOwner(_currentDeviceId())
                            ? 'Delete room'
                            : 'Leave room',
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              RoomConversationScreen(room: room),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
