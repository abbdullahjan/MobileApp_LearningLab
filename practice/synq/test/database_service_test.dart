import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:synq/core/models/message.dart';
import 'package:synq/core/store/conversation_store.dart';
import 'package:synq/core/store/database_service.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('progress persistence cannot replace a completed transfer', () async {
    final directory = await Directory.systemTemp.createTemp('synq_progress_');
    final service = await DatabaseService.open(databasePath: path.join(directory.path, 'db.sqlite'));
    await ConversationStore.load(service);
    const message = Message(id: 'progress-id', isOutgoing: true, fileName: 'file.bin', fileSize: '100 bytes', fileExt: 'bin', time: '10:00', status: TransferStatus.sending);
    await ConversationStore.addOutgoing('peer', message);
    ConversationStore.reportProgress('peer', message.copyWith(progress: .2), persist: true);
    ConversationStore.reportProgress('peer', message.copyWith(progress: .8), persist: true);
    await ConversationStore.updateMessage('peer', message.copyWith(status: TransferStatus.delivered, progress: 1));
    ConversationStore.reportProgress('peer', message.copyWith(progress: .9), persist: true);
    final row = (await service.database.query('messages', where: 'id = ?', whereArgs: ['progress-id'])).single;
    expect(row['status'], 'delivered');
    expect(row['progress'], 1.0);
    expect(ConversationStore.messagesFor('peer').single.status, TransferStatus.delivered);
    await service.close();
    ConversationStore.reset();
    await directory.delete(recursive: true);
  });

  test(
    'persists profile, settings, devices and history across reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp('synq_test_');
      final dbPath = path.join(directory.path, 'test.db');
      var service = await DatabaseService.open(databasePath: dbPath);
      final identity = (await service.profile())['device_id'];
      await service.saveProfile('Ayesha');
      await service.saveSetting('theme_mode', 'dark');
      await service.saveSetting('primary_color', '123');
      await service.saveDevice(
        id: 'device-1',
        name: 'Ahmed',
        initials: 'A',
        deviceType: 'Phone',
      );
      await service.saveConversation(
        id: 'Ahmed',
        name: 'Ahmed',
        initials: 'A',
        deviceId: 'device-1',
      );
      await ConversationStore.load(service);
      await ConversationStore.addOutgoing(
        'Ahmed',
        Message(
          id: 'message-1',
          isOutgoing: true,
          fileName: 'notes.pdf',
          fileSize: '42 KB',
          fileExt: 'pdf',
          time: '10:00',
          status: TransferStatus.sending,
          localPath: '/files/notes.pdf',
          timestamp: DateTime.utc(2026, 1, 2),
        ),
      );
      await service.close();

      service = await DatabaseService.open(databasePath: dbPath);
      expect((await service.profile())['device_id'], identity);
      expect((await service.profile())['display_name'], 'Ayesha');
      expect((await service.settings())['theme_mode'], 'dark');
      expect((await service.settings())['primary_color'], '123');
      await ConversationStore.load(service);
      expect(ConversationStore.devices.single.id, 'device-1');
      final message = ConversationStore.messagesFor('Ahmed').single;
      expect(message.localPath, '/files/notes.pdf');
      expect(message.fileSize, '42 KB');
      expect(message.timestamp, DateTime.utc(2026, 1, 2));
      expect(message.isOutgoing, isTrue);
      expect(message.status, TransferStatus.interrupted);
      await ConversationStore.clear('Ahmed');
      await service.close();
      service = await DatabaseService.open(databasePath: dbPath);
      await ConversationStore.load(service);
      expect(ConversationStore.messagesFor('Ahmed'), isEmpty);
      expect(ConversationStore.chats, hasLength(1));
      await service.close();
      ConversationStore.reset();
      await directory.delete(recursive: true);
    },
  );
}
