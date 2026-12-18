import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';

import '../models/chat.dart';
import '../models/message.dart';
import 'database_service.dart';

enum PeerAvailability { connected, checking, disconnected }

/// A cache of the database-backed conversation data used by the existing UI.
class ConversationStore {
  static final ValueNotifier<int> changes = ValueNotifier(0);
  static void changed() => changes.value++;
  static final Map<String, List<Message>> _conversations = {};
  static final List<Chat> chats = [];
  static final List<NearbyDevice> devices = [];
  static final Map<String, PeerAvailability> _availability = {};
  static PeerAvailability availabilityFor(String id) =>
      _availability[id] ??
      (devices.any((device) => device.id == id && device.isAvailable) ||
              chats.any((chat) => chat.id == id && chat.isNearby)
          ? PeerAvailability.connected
          : PeerAvailability.disconnected);
  static void setAvailability(String id, PeerAvailability availability) {
    _availability[id] = availability;
  }

  static DatabaseService? _service;
  static final Map<String, Future<void>> _progressWrites = {};

  /// Updates visible progress immediately; database writes are serialized and
  /// conditional so an old progress value cannot replace a terminal status.
  static void reportProgress(String contact, Message message, {bool persist = false}) {
    final list = messagesFor(contact);
    final index = list.indexWhere((m) => m.id == message.id);
    if (index < 0 || list[index].status != TransferStatus.sending) return;
    list[index] = message;
    changed();
    if (!persist || _progressWrites.containsKey(message.id)) return;
    final db = _service?.database;
    if (db == null) return;
    final write = db.update('messages', {'progress': message.progress},
      where: 'conversation_id = ? AND id = ? AND status = ?',
      whereArgs: [contact, message.id, TransferStatus.sending.name]).then<void>((_) {});
    _progressWrites[message.id] = write;
    write.catchError((Object error) {
      debugPrint('SYNQ progress persistence failed: $error');
    }).whenComplete(() {
      if (identical(_progressWrites[message.id], write)) _progressWrites.remove(message.id);
    });
  }

  static Future<void> load(DatabaseService service) async {
    _service = service;
    _conversations.clear();
    chats.clear();
    devices.clear();
    _availability.clear();
    final db = service.database;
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
    for (final row in await db.query('conversations')) {
      final name = row['name'] as String;
      final rows = await db.query(
        'messages',
        where: 'conversation_id = ?',
        whereArgs: [row['id']],
        orderBy: 'timestamp ASC',
      );
      final messages = rows
          .map(
            (m) => Message(
              id: m['id'] as String,
              isOutgoing: m['outgoing'] == 1,
              fileName: m['file_name'] as String,
              fileSize: m['file_size'] as String,
              fileExt: m['file_ext'] as String,
              time: m['display_time'] as String,
              status: TransferStatus.values.byName(m['status'] as String),
              progress: (m['progress'] as num).toDouble(),
              localPath: m['local_path'] as String?,
              timestamp: DateTime.parse(m['timestamp'] as String),
            ),
          )
          .toList();
      _conversations[row['id'] as String] = messages;
      chats.add(
        Chat(
          id: row['id'] as String,
          name: name,
          initials: row['initials'] as String,
          lastFileName: messages.isEmpty ? '' : messages.last.fileName,
          time: messages.isEmpty ? '' : messages.last.time,
          isNearby: false,
        ),
      );
    }
    changed();
  }

  static List<Message> messagesFor(String contact) =>
      _conversations.putIfAbsent(contact, () => []);

  static Future<void> addOutgoing(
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
        await txn.insert('messages', {
          'id': message.id,
          'conversation_id': contact,
          'file_name': message.fileName,
          'file_size': message.fileSize,
          'file_ext': message.fileExt,
          'local_path': message.localPath,
          'timestamp': (message.timestamp ?? DateTime.now())
              .toUtc()
              .toIso8601String(),
          'display_time': message.time,
          'outgoing': message.isOutgoing ? 1 : 0,
          'status': message.status.name,
          'progress': message.progress,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      });
    }
    messagesFor(contact).add(message);
    final index = chats.indexWhere((chat) => chat.id == contact);
    final current = index < 0 ? null : chats[index];
    final chat = Chat(
      id: contact,
      name: current?.name ?? name ?? contact,
      initials:
          current?.initials ??
          initials ??
          (contact.isEmpty ? '?' : contact[0].toUpperCase()),
      lastFileName: message.fileName,
      time: message.time,
      isNearby: ConversationStore.devices.any(
        (d) => d.id == contact && d.isAvailable,
      ),
    );
    if (index < 0) {
      chats.add(chat);
    } else {
      chats[index] = chat;
    }
    changed();
  }

  static Future<void> updateMessage(String contact, Message message) async {
    final list = messagesFor(contact);
    final index = list.indexWhere((m) => m.id == message.id);
    if (index < 0) return;
    // Wait for at most one in-flight progress write before a status change.
    try { await _progressWrites[message.id]; } catch (_) {}
    await _service?.database.update(
      'messages',
      {
        'status': message.status.name,
        'progress': message.progress,
        'local_path': message.localPath,
      },
      where: 'conversation_id = ? AND id = ?',
      whereArgs: [contact, message.id],
    );
    final currentIndex = list.indexWhere((m) => m.id == message.id);
    if (currentIndex < 0) return;
    list[currentIndex] = message;
    changed();
  }

  static Future<void> clear(String contact) async {
    await _service?.database.delete(
      'messages',
      where: 'conversation_id = ?',
      whereArgs: [contact],
    );
    messagesFor(contact).clear();
    final index = chats.indexWhere((chat) => chat.id == contact);
    if (index >= 0) {
      final chat = chats[index];
      chats[index] = Chat(
        id: chat.id,
        name: chat.name,
        initials: chat.initials,
        lastFileName: '',
        time: '',
        isNearby: chat.isNearby,
      );
    }
    changed();
  }

  static void reset() {
    _service = null;
    _conversations.clear();
    chats.clear();
    devices.clear();
    _availability.clear();
  }
}
