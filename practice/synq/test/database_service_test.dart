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
