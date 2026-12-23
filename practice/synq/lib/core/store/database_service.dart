import 'dart:math';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../models/room.dart';

/// Local metadata only; file contents remain in device storage.
class DatabaseService {
  DatabaseService(this.database);

  final Database database;
  static DatabaseService? instance;

  static Future<DatabaseService> open({String? databasePath}) async {
    final db = await openDatabase(
      databasePath ?? path.join(await getDatabasesPath(), 'synq.db'),
      version: 3,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await _createV1(db);
        await _migrateV1toV2(db);
        await _migrateV2toV3(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _migrateV1toV2(db);
        if (oldVersion < 3) await _migrateV2toV3(db);
      },
    );
    final service = DatabaseService(db);
    await service._initialize();
    return service;
  }

  static Future<void> _createV1(Database db) async {
    await db.execute(
      'CREATE TABLE user_profile (id INTEGER PRIMARY KEY CHECK (id = 1), device_id TEXT NOT NULL UNIQUE, display_name TEXT)',
    );
    await db.execute(
      'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE devices (id TEXT PRIMARY KEY, name TEXT NOT NULL, initials TEXT NOT NULL, device_type TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE conversations (id TEXT PRIMARY KEY, device_id TEXT REFERENCES devices(id), name TEXT NOT NULL, initials TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE messages ('
      '  id TEXT NOT NULL,'
      '  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,'
      '  file_name TEXT NOT NULL DEFAULT \'\','
      '  file_size TEXT NOT NULL DEFAULT \'\','
      '  file_ext TEXT NOT NULL DEFAULT \'\','
      '  local_path TEXT,'
      '  timestamp TEXT NOT NULL,'
      '  display_time TEXT NOT NULL,'
      '  outgoing INTEGER NOT NULL,'
      '  status TEXT NOT NULL,'
      '  progress REAL NOT NULL DEFAULT 0,'
      '  PRIMARY KEY (conversation_id, id)'
      ')',
    );
  }

  static Future<void> _migrateV1toV2(Database db) async {
    // Add new columns to messages (safe — ignores if already present).
    final pragmaRows = await db.rawQuery("PRAGMA table_info('messages')");
    final cols = pragmaRows.map((r) => r['name'] as String).toSet();

    if (!cols.contains('message_type')) {
      await db.execute(
        "ALTER TABLE messages ADD COLUMN message_type TEXT NOT NULL DEFAULT 'file'",
      );
    }
    if (!cols.contains('text_content')) {
      await db.execute(
        'ALTER TABLE messages ADD COLUMN text_content TEXT',
      );
    }
    if (!cols.contains('caption')) {
      await db.execute(
        'ALTER TABLE messages ADD COLUMN caption TEXT',
      );
    }
    if (!cols.contains('reply_to_id')) {
      await db.execute(
        'ALTER TABLE messages ADD COLUMN reply_to_id TEXT',
      );
    }
    if (!cols.contains('reply_to_preview')) {
      await db.execute(
        'ALTER TABLE messages ADD COLUMN reply_to_preview TEXT',
      );
    }
    if (!cols.contains('delivery_status')) {
      await db.execute(
        "ALTER TABLE messages ADD COLUMN delivery_status TEXT NOT NULL DEFAULT 'sent'",
      );
    }
    if (!cols.contains('file_hash')) {
      await db.execute(
        'ALTER TABLE messages ADD COLUMN file_hash TEXT',
      );
    }
    if (!cols.contains('thumbnail_path')) {
      await db.execute(
        'ALTER TABLE messages ADD COLUMN thumbnail_path TEXT',
      );
    }

    // Rooms table (Phase 6).
    await db.execute(
      'CREATE TABLE IF NOT EXISTS rooms ('
      '  id TEXT PRIMARY KEY,'
      '  name TEXT NOT NULL,'
      '  owner_id TEXT NOT NULL,'
      '  member_ids TEXT NOT NULL DEFAULT \'[]\','
      '  created_at TEXT NOT NULL'
      ')',
    );

    // Room messages table.
    await db.execute(
      'CREATE TABLE IF NOT EXISTS room_messages ('
      '  id TEXT NOT NULL,'
      '  room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,'
      '  sender_id TEXT NOT NULL,'
      '  sender_name TEXT NOT NULL,'
      '  message_type TEXT NOT NULL DEFAULT \'text\','
      '  text_content TEXT,'
      '  file_name TEXT NOT NULL DEFAULT \'\','
      '  file_size TEXT NOT NULL DEFAULT \'\','
      '  file_ext TEXT NOT NULL DEFAULT \'\','
      '  local_path TEXT,'
      '  caption TEXT,'
      '  reply_to_id TEXT,'
      '  reply_to_preview TEXT,'
      '  timestamp TEXT NOT NULL,'
      '  display_time TEXT NOT NULL,'
      '  PRIMARY KEY (room_id, id)'
      ')',
    );

    // QR pairing tokens (Phase 7).
    await db.execute(
      'CREATE TABLE IF NOT EXISTS pairing_tokens ('
      '  token TEXT PRIMARY KEY,'
      '  device_id TEXT NOT NULL,'
      '  device_name TEXT NOT NULL,'
      '  port INTEGER NOT NULL,'
      '  created_at TEXT NOT NULL,'
      '  expires_at TEXT NOT NULL,'
      '  used INTEGER NOT NULL DEFAULT 0'
      ')',
    );
  }

  Future<void> _initialize() async {
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await database.insert('user_profile', {
      'id': 1,
      'device_id': id,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await database.update(
      'messages',
      {'status': 'interrupted'},
      where: 'status IN (?, ?)',
      whereArgs: ['sending', 'readyToReceive'],
    );
  }

  // ── Profile ───────────────────────────────────────────────────────────────

  Future<Map<String, Object?>> profile() async => (await database.query(
    'user_profile',
    where: 'id = ?',
    whereArgs: [1],
  )).single;

  Future<void> saveProfile(String name) async => database.update(
    'user_profile',
    {'display_name': name},
    where: 'id = ?',
    whereArgs: [1],
  );

  // ── Settings ──────────────────────────────────────────────────────────────

  Future<Map<String, String>> settings() async => {
    for (final row in await database.query('settings'))
      row['key'] as String: row['value'] as String,
  };

  Future<void> saveSetting(String key, String value) async => database.insert(
    'settings',
    {'key': key, 'value': value},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  // ── Devices ───────────────────────────────────────────────────────────────

  Future<void> saveDevice({
    required String id,
    required String name,
    required String initials,
    required String deviceType,
  }) async {
    await database.transaction((txn) async {
      final values = {
        'name': name,
        'initials': initials,
        'device_type': deviceType,
      };
      final count = await txn.update(
        'devices',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (count == 0) await txn.insert('devices', {'id': id, ...values});
    });
  }

  // ── Conversations ─────────────────────────────────────────────────────────

  static Future<void> _migrateV2toV3(Database db) async {
    // Per-conversation auto-accept for incoming file offers.
    final pragmaRows = await db.rawQuery("PRAGMA table_info('conversations')");
    final cols = pragmaRows.map((r) => r['name'] as String).toSet();
    if (!cols.contains('auto_accept')) {
      await db.execute(
        'ALTER TABLE conversations ADD COLUMN auto_accept INTEGER NOT NULL DEFAULT 0',
      );
    }
  }

  Future<void> saveConversation({
    required String id,
    required String name,
    required String initials,
    String? deviceId,
    bool autoAccept = false,
  }) async {
    await database.insert('conversations', {
      'id': id,
      'name': name,
      'initials': initials,
      'device_id': deviceId,
      'auto_accept': autoAccept ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> updateConversationAutoAccept(String id, bool value) =>
      database.update(
        'conversations',
        {'auto_accept': value ? 1 : 0},
        where: 'id = ?',
        whereArgs: [id],
      );

  // ── Messages ──────────────────────────────────────────────────────────────

  Future<void> updateMessageStatus(
    String conversationId,
    String messageId,
    String status,
    double progress,
  ) async {
    await database.update(
      'messages',
      {'status': status, 'progress': progress},
      where: 'conversation_id = ? AND id = ?',
      whereArgs: [conversationId, messageId],
    );
  }

  Future<void> updateThumbnailPath(
    String conversationId,
    String messageId,
    String thumbnailPath,
  ) async {
    await database.update(
      'messages',
      {'thumbnail_path': thumbnailPath},
      where: 'conversation_id = ? AND id = ?',
      whereArgs: [conversationId, messageId],
    );
  }

  Future<void> updateDeliveryStatus(
    String conversationId,
    String messageId,
    String deliveryStatus,
  ) async {
    await database.update(
      'messages',
      {'delivery_status': deliveryStatus},
      where: 'conversation_id = ? AND id = ?',
      whereArgs: [conversationId, messageId],
    );
  }

  // ── Rooms ─────────────────────────────────────────────────────────────────

  Future<List<Map<String, Object?>>> queryRooms() =>
      database.query('rooms', orderBy: 'created_at ASC');

  Future<void> saveRoom(Room room) async {
    await database.insert(
      'rooms',
      {
        'id': room.id,
        'name': room.name,
        'owner_id': room.ownerId,
        'member_ids': room.memberIds.join(','),
        'created_at': room.createdAt.toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteRoom(String roomId) async {
    await database.delete('rooms', where: 'id = ?', whereArgs: [roomId]);
  }

  Future<void> updateRoomMembers(String roomId, List<String> memberIds) async {
    await database.update(
      'rooms',
      {'member_ids': memberIds.join(',')},
      where: 'id = ?',
      whereArgs: [roomId],
    );
  }

  Future<List<Map<String, Object?>>> queryRoomMessages(String roomId) =>
      database.query(
        'room_messages',
        where: 'room_id = ?',
        whereArgs: [roomId],
        orderBy: 'timestamp ASC',
      );

  Future<void> insertRoomMessage(Map<String, Object?> values) async {
    await database.insert(
      'room_messages',
      values,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  // ── Pairing tokens ────────────────────────────────────────────────────────

  Future<void> savePairingToken({
    required String token,
    required String deviceId,
    required String deviceName,
    required int port,
    required DateTime expiresAt,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('pairing_tokens', {
      'token': token,
      'device_id': deviceId,
      'device_name': deviceName,
      'port': port,
      'created_at': now,
      'expires_at': expiresAt.toUtc().toIso8601String(),
      'used': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, Object?>?> consumePairingToken(String token) async {
    final rows = await database.query(
      'pairing_tokens',
      where: 'token = ? AND used = 0 AND expires_at > ?',
      whereArgs: [token, DateTime.now().toUtc().toIso8601String()],
    );
    if (rows.isEmpty) return null;
    await database.update(
      'pairing_tokens',
      {'used': 1},
      where: 'token = ?',
      whereArgs: [token],
    );
    return rows.first;
  }

  Future<void> cleanExpiredTokens() async {
    await database.delete(
      'pairing_tokens',
      where: 'expires_at < ?',
      whereArgs: [DateTime.now().toUtc().toIso8601String()],
    );
  }

  Future<void> close() => database.close();
}
