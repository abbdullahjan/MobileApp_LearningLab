import 'dart:math';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// Local metadata only; file contents remain in device storage.
class DatabaseService {
  DatabaseService(this.database);

  final Database database;
  static DatabaseService? instance;

  static Future<DatabaseService> open({String? databasePath}) async {
    final db = await openDatabase(
      databasePath ?? path.join(await getDatabasesPath(), 'synq.db'),
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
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
          'CREATE TABLE messages (id TEXT NOT NULL, conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE, file_name TEXT NOT NULL, file_size TEXT NOT NULL, file_ext TEXT NOT NULL, local_path TEXT, timestamp TEXT NOT NULL, display_time TEXT NOT NULL, outgoing INTEGER NOT NULL, status TEXT NOT NULL, progress REAL NOT NULL DEFAULT 0, PRIMARY KEY (conversation_id, id))',
        );
      },
    );
    final service = DatabaseService(db);
    await service._initialize();
    return service;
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
  Future<Map<String, String>> settings() async => {
    for (final row in await database.query('settings'))
      row['key'] as String: row['value'] as String,
  };
  Future<void> saveSetting(String key, String value) async => database.insert(
    'settings',
    {'key': key, 'value': value},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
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

  Future<void> saveConversation({
    required String id,
    required String name,
    required String initials,
    String? deviceId,
  }) async {
    await database.insert('conversations', {
      'id': id,
      'name': name,
      'initials': initials,
      'device_id': deviceId,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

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

  Future<void> close() => database.close();
}
