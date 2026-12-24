import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import '../models/message.dart';
import '../models/room.dart';
import 'database_service.dart';

// conversation_store.dart export fix — PeerAvailability lives in this file

enum PeerAvailability { connected, checking, disconnected }

/// Central in-memory store for all conversations, devices, and rooms.
///
/// Uses a [ValueNotifier<int>] counter so any widget can addListener for
/// fine-grained rebuild control without a full state-management library.
class ConversationStore {
  static final ValueNotifier<int> changes = ValueNotifier(0);
  static void changed() => changes.value++;

  static final Map<String, List<Message>> _conversations = {};
  static final List<Chat> chats = [];
  static final List<NearbyDevice> devices = [];
  static final List<Room> rooms = [];
  static final Map<String, PeerAvailability> _availability = {};
  static final Set<String> _trusted = {};
  static final Set<String> _trustPrompted = {};
  static final Map<String, Future<void>> _progressWrites = {};

  static DatabaseService? _service;

  // ── Availability ──────────────────────────────────────────────────────────

  static PeerAvailability availabilityFor(String id) =>
      _availability[id] ??
      (devices.any((d) => d.id == id && d.isAvailable) ||
              chats.any((c) => c.id == id && c.isNearby)
          ? PeerAvailability.connected
          : PeerAvailability.disconnected);

  static void setAvailability(String id, PeerAvailability availability) =>
      _availability[id] = availability;

  static bool isTrusted(String id) => _trusted.contains(id);
  static bool shouldAskTrust(String id) =>
      devices.any((device) => device.id == id) && !_trustPrompted.contains(id);

  static Future<void> setTrust(String id, bool trusted) async {
    await _service?.database.insert('contact_trust', {
      'device_id': id,
      'is_trusted': trusted ? 1 : 0,
      'prompted': 1,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (trusted) {
      _trusted.add(id);
    } else {
      _trusted.remove(id);
    }
    _trustPrompted.add(id);
    changed();
  }

  // ── All-messages accessor (for receipt handler in LanService) ─────────────

  static Iterable<MapEntry<String, List<Message>>> get allMessages =>
      _conversations.entries;

  // ── Progress reporting (Phase 1 — speed/ETA aware) ───────────────────────

  static void reportProgress(
    String contact,
    Message message, {
    bool persist = false,
  }) {
    final list = messagesFor(contact);
    final index = list.indexWhere((m) => m.id == message.id);
    if (index < 0 || list[index].status != TransferStatus.sending) return;
    list[index] = message;
    changed();
    if (!persist || _progressWrites.containsKey(message.id)) return;
    final db = _service?.database;
    if (db == null) return;
    final write = db
        .update(
          'messages',
          {'progress': message.progress},
          where: 'conversation_id = ? AND id = ? AND status = ?',
          whereArgs: [contact, message.id, TransferStatus.sending.name],
        )
        .then<void>((_) {});
    _progressWrites[message.id] = write;
    write
        .catchError((Object e) {
          debugPrint('SYNQ progress persistence failed: $e');
        })
        .whenComplete(() {
          if (identical(_progressWrites[message.id], write)) {
            _progressWrites.remove(message.id);
          }
        });
  }

  // ── Load from DB ──────────────────────────────────────────────────────────

  static Future<void> load(DatabaseService service) async {
    _service = service;
    _conversations.clear();
    chats.clear();
    devices.clear();
    rooms.clear();
    _availability.clear();
    _trusted.clear();
    _trustPrompted.clear();

    final db = service.database;

    for (final row in await db.query('contact_trust')) {
      final id = row['device_id'] as String;
      if (row['is_trusted'] == 1) _trusted.add(id);
      if (row['prompted'] == 1) _trustPrompted.add(id);
    }

    // Known devices.
    for (final row in await db.query('devices')) {
      devices.add(
        NearbyDevice(
          id: row['id'] as String,
          name: row['name'] as String,
          initials: row['initials'] as String,
          deviceType: row['device_type'] as String,
          isAvailable: false,
        ),
      );
    }

    // Conversations + messages.
    for (final row in await db.query('conversations')) {
      final convId = row['id'] as String;
      final name = row['name'] as String;
      final rows = await db.query(
        'messages',
        where: 'conversation_id = ?',
        whereArgs: [convId],
        orderBy: 'timestamp ASC',
      );
      final messages = rows.map(_rowToMessage).toList();
      _conversations[convId] = messages;
      chats.add(
        _buildChat(
          id: convId,
          name: name,
          initials: row['initials'] as String,
          messages: messages,
          isNearby: false,
        ),
      );
    }

    // Rooms.
    for (final row in await service.queryRooms()) {
      rooms.add(_rowToRoom(row));
    }

    changed();
  }

  static Message _rowToMessage(Map<String, Object?> m) {
    final typeStr = m['message_type'] as String? ?? 'file';
    final statusStr = m['status'] as String? ?? 'interrupted';
    final deliveryStr = m['delivery_status'] as String? ?? 'sent';
    return Message(
      id: m['id'] as String,
      isOutgoing: m['outgoing'] == 1,
      messageType: MessageType.values.firstWhere(
        (t) => t.name == typeStr,
        orElse: () => MessageType.file,
      ),
      fileName: m['file_name'] as String? ?? '',
      fileSize: m['file_size'] as String? ?? '',
      fileExt: m['file_ext'] as String? ?? '',
      time: m['display_time'] as String? ?? '',
      status: TransferStatus.values.firstWhere(
        (s) => s.name == statusStr,
        orElse: () => TransferStatus.interrupted,
      ),
      progress: (m['progress'] as num? ?? 0).toDouble(),
      localPath: m['local_path'] as String?,
      fileHash: m['file_hash'] as String?,
      textContent: m['text_content'] as String?,
      replyToId: m['reply_to_id'] as String?,
      replyToPreview: m['reply_to_preview'] as String?,
      deliveryStatus: DeliveryStatus.values.firstWhere(
        (d) => d.name == deliveryStr,
        orElse: () => DeliveryStatus.sent,
      ),
      timestamp: m['timestamp'] != null
          ? DateTime.tryParse(m['timestamp'] as String)
          : null,
    );
  }

  static Room _rowToRoom(Map<String, Object?> row) {
    final membersStr = row['member_ids'] as String? ?? '';
    final members = membersStr.isEmpty
        ? <String>[]
        : membersStr.split(',').where((s) => s.isNotEmpty).toList();
    return Room(
      id: row['id'] as String,
      name: row['name'] as String,
      ownerId: row['owner_id'] as String,
      memberIds: members,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  static Chat _buildChat({
    required String id,
    required String name,
    required String initials,
    required List<Message> messages,
    required bool isNearby,
    int unreadCount = 0,
  }) {
    final last = messages.isEmpty ? null : messages.last;
    return Chat(
      id: id,
      name: name,
      initials: initials,
      lastFileName: last?.messageType == MessageType.file
          ? (last?.fileName ?? '')
          : '',
      lastText: last?.messageType == MessageType.text
          ? (last?.textContent ?? '')
          : '',
      time: last?.time ?? '',
      isNearby: isNearby,
      unreadCount: unreadCount,
    );
  }

  // ── Accessors ─────────────────────────────────────────────────────────────

  static List<Message> messagesFor(String contact) =>
      _conversations.putIfAbsent(contact, () => []);

  // ── Add message (file or text) ────────────────────────────────────────────

  static Future<void> addMessage(
    String contact,
    Message message, {
    String? name,
    String? initials,
  }) async {
    final db = _service?.database;
    if (db != null) {
      await db.transaction((txn) async {
        await txn.insert('conversations', {
          'id': contact,
          'name': name ?? contact,
          'initials':
              initials ?? (contact.isEmpty ? '?' : contact[0].toUpperCase()),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert(
          'messages',
          _messageToRow(contact, message),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      });
    }
    messagesFor(contact).add(message);
    _upsertChat(contact, message, name: name, initials: initials);
    changed();
  }

  /// Kept for backward-compat (original name used by older code paths).
  static Future<void> addOutgoing(
    String contact,
    Message message, {
    String? name,
    String? initials,
  }) => addMessage(contact, message, name: name, initials: initials);

  static Map<String, Object?> _messageToRow(String contact, Message m) => {
    'id': m.id,
    'conversation_id': contact,
    'message_type': m.messageType.name,
    'file_name': m.fileName,
    'file_size': m.fileSize,
    'file_ext': m.fileExt,
    'local_path': m.localPath,
    'timestamp': (m.timestamp ?? DateTime.now()).toUtc().toIso8601String(),
    'display_time': m.time,
    'outgoing': m.isOutgoing ? 1 : 0,
    'status': m.status.name,
    'progress': m.progress,
    'text_content': m.textContent,
    'caption': m.textContent, // caption == textContent for file+caption
    'reply_to_id': m.replyToId,
    'reply_to_preview': m.replyToPreview,
    'delivery_status': m.deliveryStatus.name,
    'file_hash': m.fileHash,
  };

  static void _upsertChat(
    String contact,
    Message message, {
    String? name,
    String? initials,
  }) {
    final index = chats.indexWhere((c) => c.id == contact);
    final current = index < 0 ? null : chats[index];
    final chat = Chat(
      id: contact,
      name: current?.name ?? name ?? contact,
      initials:
          current?.initials ??
          initials ??
          (contact.isEmpty ? '?' : contact[0].toUpperCase()),
      lastFileName: message.messageType == MessageType.file
          ? message.fileName
          : (current?.lastFileName ?? ''),
      lastText: message.messageType == MessageType.text
          ? (message.textContent ?? '')
          : (current?.lastText ?? ''),
      time: message.time,
      isNearby: devices.any((d) => d.id == contact && d.isAvailable),
      unreadCount: message.isOutgoing
          ? (current?.unreadCount ?? 0)
          : (current?.unreadCount ?? 0) + 1,
    );
    if (index < 0) {
      chats.add(chat);
    } else {
      chats[index] = chat;
    }
  }

  // ── Update message ────────────────────────────────────────────────────────

  static Future<void> updateMessage(String contact, Message message) async {
    final list = messagesFor(contact);
    final index = list.indexWhere((m) => m.id == message.id);
    if (index < 0) return;
    // Wait for any in-flight progress write before writing a terminal status.
    try {
      await _progressWrites[message.id];
    } catch (_) {}
    final db = _service?.database;
    if (db != null) {
      await db.update(
        'messages',
        {
          'status': message.status.name,
          'progress': message.progress,
          'local_path': message.localPath,
          'delivery_status': message.deliveryStatus.name,
          'file_hash': message.fileHash,
        },
        where: 'conversation_id = ? AND id = ?',
        whereArgs: [contact, message.id],
      );
    }
    final currentIndex = list.indexWhere((m) => m.id == message.id);
    if (currentIndex >= 0) list[currentIndex] = message;
    // Refresh chat row preview.
    final chatIdx = chats.indexWhere((c) => c.id == contact);
    if (chatIdx >= 0) {
      final msgs = messagesFor(contact);
      final last = msgs.isEmpty ? null : msgs.last;
      final c = chats[chatIdx];
      chats[chatIdx] = Chat(
        id: c.id,
        name: c.name,
        initials: c.initials,
        lastFileName: last?.messageType == MessageType.file
            ? (last?.fileName ?? c.lastFileName)
            : c.lastFileName,
        lastText: last?.messageType == MessageType.text
            ? (last?.textContent ?? c.lastText)
            : c.lastText,
        time: last?.time ?? c.time,
        isNearby: c.isNearby,
        unreadCount: c.unreadCount,
      );
    }
    changed();
  }

  // ── Mark conversation read (Phase 5) ──────────────────────────────────────

  static void markRead(String contact) {
    final idx = chats.indexWhere((c) => c.id == contact);
    if (idx < 0) return;
    final c = chats[idx];
    if (c.unreadCount == 0) return;
    chats[idx] = Chat(
      id: c.id,
      name: c.name,
      initials: c.initials,
      lastFileName: c.lastFileName,
      lastText: c.lastText,
      time: c.time,
      isNearby: c.isNearby,
      unreadCount: 0,
    );
    changed();
  }

  // ── Clear conversation ────────────────────────────────────────────────────

  /// Delete metadata and messages, leaving the actual shared files untouched.
  static Future<bool> deleteChat(String contact) async {
    final messages = _conversations[contact];
    if (messages != null &&
        messages.any(
          (message) =>
              message.messageType == MessageType.file &&
              (message.status == TransferStatus.sending ||
                  message.status == TransferStatus.readyToReceive),
        )) {
      return false;
    }
    await _service?.database.transaction((txn) async {
      await txn.delete('conversations', where: 'id = ?', whereArgs: [contact]);
      await txn.delete(
        'contact_trust',
        where: 'device_id = ?',
        whereArgs: [contact],
      );
    });
    _trusted.remove(contact);
    _trustPrompted.remove(contact);
    messages?.clear();
    _conversations.remove(contact);
    chats.removeWhere((chat) => chat.id == contact);
    changed();
    return true;
  }

  static Future<void> clear(String contact) async {
    await _service?.database.delete(
      'messages',
      where: 'conversation_id = ?',
      whereArgs: [contact],
    );
    messagesFor(contact).clear();
    final index = chats.indexWhere((c) => c.id == contact);
    if (index >= 0) {
      final c = chats[index];
      chats[index] = Chat(
        id: c.id,
        name: c.name,
        initials: c.initials,
        lastFileName: '',
        time: '',
        isNearby: c.isNearby,
      );
    }
    changed();
  }

  // ── Thumbnail path update ─────────────────────────────────────────────────

  static Future<void> updateThumbnailPath(
    String contact,
    String messageId,
    String thumbnailPath,
  ) async {
    await _service?.updateThumbnailPath(contact, messageId, thumbnailPath);
    // The thumbnail is a display-only extra; no need to rebuild the message
    // object in memory — the ThumbnailService cache handles display.
  }

  // ── Room helpers (Phase 6) ────────────────────────────────────────────────

  static Future<void> addRoom(Room room) async {
    await _service?.saveRoom(room);
    rooms.add(room);
    changed();
  }

  static Future<void> updateRoom(Room room) async {
    await _service?.saveRoom(room);
    final idx = rooms.indexWhere((r) => r.id == room.id);
    if (idx >= 0) rooms[idx] = room;
    changed();
  }

  static Future<void> removeRoom(String roomId) async {
    await _service?.deleteRoom(roomId);
    rooms.removeWhere((r) => r.id == roomId);
    changed();
  }

  // ── Reset ─────────────────────────────────────────────────────────────────

  static void reset() {
    _service = null;
    _conversations.clear();
    chats.clear();
    devices.clear();
    rooms.clear();
    _availability.clear();
    _trusted.clear();
    _trustPrompted.clear();
  }
}
