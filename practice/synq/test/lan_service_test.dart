import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:synq/core/models/message.dart';
import 'package:synq/core/models/user_profile.dart';
import 'package:synq/core/network/lan_service.dart';
import 'package:synq/core/store/conversation_store.dart';
import 'package:synq/core/store/database_service.dart';

Future<void> waitFor(bool Function() predicate) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) throw TimeoutException('condition');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('missed heartbeats check before expiry and a response restores availability', () async {
    UserProfile.displayName = 'Local';
    await LanService.instance.start('availability-local');
    final socket = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    void announce() => socket.send(
      utf8.encode(
        jsonEncode({
          'app': 'synq1',
          'id': 'availability-peer',
          'name': 'Peer',
          'port': 12345,
          'reply': true,
        }),
      ),
      InternetAddress.loopbackIPv4,
      45981,
    );
    announce();
    await waitFor(
      () =>
          ConversationStore.availabilityFor('availability-peer') ==
          PeerAvailability.connected,
    );
    final now = DateTime.now();
    LanService.instance.updatePeerStates(now.add(const Duration(seconds: 13)));
    expect(
      ConversationStore.availabilityFor('availability-peer'),
      PeerAvailability.checking,
    );
    LanService.instance.updatePeerStates(now.add(const Duration(seconds: 42)));
    expect(
      ConversationStore.availabilityFor('availability-peer'),
      PeerAvailability.checking,
    );
    LanService.instance.updatePeerStates(now.add(const Duration(seconds: 44)));
    expect(
      ConversationStore.availabilityFor('availability-peer'),
      PeerAvailability.disconnected,
    );
    announce();
    await waitFor(
      () =>
          ConversationStore.availabilityFor('availability-peer') ==
          PeerAvailability.connected,
    );
    await LanService.instance.resume();
    expect(
      ConversationStore.availabilityFor('availability-peer'),
      PeerAvailability.checking,
    );
    announce();
    await waitFor(
      () =>
          ConversationStore.availabilityFor('availability-peer') ==
          PeerAvailability.connected,
    );
    socket.close();
    await LanService.instance.stop();
    ConversationStore.reset();
  });

  test(
    'discovery request receives a direct response at its source port',
    () async {
      UserProfile.displayName = 'Local';
      await LanService.instance.start('local-handshake');
      final socket = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final response = Completer<Map<String, dynamic>>();
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final packet = socket.receive();
        if (packet == null) return;
        final data =
            jsonDecode(utf8.decode(packet.data)) as Map<String, dynamic>;
        if (data['reply'] == true && !response.isCompleted) {
          response.complete(data);
        }
      });
      socket.send(
        utf8.encode(
          jsonEncode({
            'app': 'synq1',
            'id': 'remote-handshake',
            'name': 'Remote',
            'port': 12345,
          }),
        ),
        InternetAddress.loopbackIPv4,
        45981,
      );
      final data = await response.future.timeout(const Duration(seconds: 10));
      expect(data['id'], 'local-handshake');
      expect(data['port'], LanService.instance.serverPort);
      expect(
        ConversationStore.devices.any(
          (device) => device.id == 'remote-handshake' && device.isAvailable,
        ),
        isTrue,
      );
      socket.close();
      await LanService.instance.stop();
      ConversationStore.reset();
    },
  );

  test(
    'cancellation persists failure and retry sends the same record',
    () async {
      final dir = await Directory.systemTemp.createTemp('synq_retry_test_');
      final db = await DatabaseService.open(
        databasePath: p.join(dir.path, 'synq.db'),
      );
      DatabaseService.instance = db;
      await ConversationStore.load(db);
      UserProfile.displayName = 'Sender';
      final firstOffer = Completer<void>();
      final release = Completer<void>();
      var offers = 0;
      final peer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      peer.listen((request) async {
        if (request.uri.path == '/offer') {
          await request.drain<void>();
          offers++;
          if (offers == 1) {
            firstOffer.complete();
            await release.future;
          }
          request.response.write(jsonEncode({'token': 'retry-token'}));
        } else {
          await request.drain<void>();
          request.response.write('received');
        }
        try {
          await request.response.close();
        } catch (_) {}
      });
      await LanService.instance.start('retry-sender');
      final broadcast = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      broadcast.send(
        utf8.encode(
          jsonEncode({
            'app': 'synq1',
            'id': 'retry-peer',
            'name': 'Peer',
            'port': peer.port,
          }),
        ),
        InternetAddress.loopbackIPv4,
        45981,
      );
      await waitFor(
        () => ConversationStore.devices.any(
          (device) => device.id == 'retry-peer',
        ),
      );
      final file = File(p.join(dir.path, 'retry.txt'))
        ..writeAsStringSync('retry content');
      await LanService.instance.send('retry-peer', file.path);
      await firstOffer.future.timeout(const Duration(seconds: 10));
      final id = ConversationStore.messagesFor('retry-peer').single.id;
      LanService.instance.cancel(id);
      await waitFor(
        () =>
            ConversationStore.messagesFor('retry-peer').single.status ==
            TransferStatus.failed,
      );
      expect(
        (await db.database.query(
          'messages',
          where: 'id = ?',
          whereArgs: [id],
        )).single['status'],
        'failed',
      );
      release.complete();
      await LanService.instance.retry(
        'retry-peer',
        ConversationStore.messagesFor('retry-peer').single,
      );
      await waitFor(
        () =>
            ConversationStore.messagesFor('retry-peer').single.status ==
            TransferStatus.delivered,
      );
      expect(ConversationStore.messagesFor('retry-peer').single.id, id);
      expect(offers, 2);
      broadcast.close();
      await LanService.instance.stop();
      await peer.close(force: true);
      ConversationStore.reset();
      DatabaseService.instance = null;
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test(
    'sends real bytes and waits for receipt before marking delivered',
    () async {
      final dir = await Directory.systemTemp.createTemp('synq_lan_test_');
      final db = await DatabaseService.open(
        databasePath: p.join(dir.path, 'synq.db'),
      );
      DatabaseService.instance = db;
      await ConversationStore.load(db);
      UserProfile.displayName = 'Sender';
      final received = <int>[];
      final uploadFinished = Completer<void>();
      final acknowledge = Completer<void>();
      final peer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      peer.listen((request) async {
        if (request.uri.path == '/offer') {
          await utf8.decoder.bind(request).join();
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode({'token': 'test-token'}));
        } else if (request.uri.path == '/upload') {
          await for (final chunk in request) {
            received.addAll(chunk);
          }
          uploadFinished.complete();
          await acknowledge.future;
          request.response.write('received');
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      });
      await LanService.instance.start('local-device');
      final broadcast = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      broadcast.send(
        utf8.encode(
          jsonEncode({
            'app': 'synq1',
            'id': 'remote-device',
            'name': 'Receiver',
            'port': peer.port,
          }),
        ),
        InternetAddress.loopbackIPv4,
        45981,
      );
      await waitFor(
        () => ConversationStore.devices.any(
          (device) => device.id == 'remote-device',
        ),
      );
      final file = File(p.join(dir.path, 'payload.txt'));
      final bytes = utf8.encode('Actual file contents');
      await file.writeAsBytes(bytes);
      await LanService.instance.send('remote-device', file.path);
      await uploadFinished.future.timeout(const Duration(seconds: 10));
      expect(received, bytes);
      await LanService.instance.resume();
      expect(
        ConversationStore.messagesFor('remote-device').single.status,
        TransferStatus.sending,
      );
      acknowledge.complete();
      await waitFor(
        () =>
            ConversationStore.messagesFor('remote-device').single.status ==
            TransferStatus.delivered,
      );
      final persisted = await db.database.query(
        'messages',
        where: 'conversation_id = ?',
        whereArgs: ['remote-device'],
      );
      expect(persisted.single['status'], 'delivered');
      broadcast.close();
      await LanService.instance.stop();
      await peer.close(force: true);
      ConversationStore.reset();
      DatabaseService.instance = null;
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test(
    'accepts an incoming offer and acknowledges only after saving bytes',
    () async {
      final dir = await Directory.systemTemp.createTemp('synq_receive_test_');
      final db = await DatabaseService.open(
        databasePath: p.join(dir.path, 'synq.db'),
      );
      DatabaseService.instance = db;
      await ConversationStore.load(db);
      UserProfile.displayName = 'Receiver';
      LanService.instance.storageDirectoryOverride = dir;
      await LanService.instance.start('receiver-id');
      final broadcast = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      broadcast.send(
        utf8.encode(
          jsonEncode({
            'app': 'synq1',
            'id': 'sender-id',
            'name': 'Sender',
            'port': 12345,
          }),
        ),
        InternetAddress.loopbackIPv4,
        45981,
      );
      await waitFor(
        () =>
            ConversationStore.devices.any((device) => device.id == 'sender-id'),
      );
      final client = HttpClient();
      final uri = Uri(
        scheme: 'http',
        host: '127.0.0.1',
        port: LanService.instance.serverPort,
      );
      final id = 'a' * 48;
      final bytes = utf8.encode('Received file bytes');
      final offer = await client.postUrl(uri.replace(path: '/offer'));
      final body = utf8.encode(
        jsonEncode({
          'sender': 'sender-id',
          'id': id,
          'name': 'example.txt',
          'size': bytes.length,
        }),
      );
      offer.contentLength = body.length;
      offer.add(body);
      final responseFuture = offer.close();
      await waitFor(
        () => ConversationStore.messagesFor('sender-id').isNotEmpty,
      );
      expect(
        ConversationStore.messagesFor('sender-id').single.status,
        TransferStatus.readyToReceive,
      );
      LanService.instance.accept(id);
      final response = await responseFuture.timeout(
        const Duration(seconds: 10),
      );
      final token =
          (jsonDecode(await utf8.decoder.bind(response).join())
                  as Map<String, dynamic>)['token']
              as String;
      final upload = await client.postUrl(
        uri.replace(path: '/upload', queryParameters: {'token': token}),
      );
      upload.contentLength = bytes.length;
      upload.add(bytes);
      final receipt = await upload.close().timeout(const Duration(seconds: 10));
      expect(await utf8.decoder.bind(receipt).join(), 'received');
      final message = ConversationStore.messagesFor('sender-id').single;
      expect(message.status, TransferStatus.received);
      expect(message.fileName, 'example.txt');
      expect(await File(message.localPath!).readAsBytes(), bytes);
      final persisted = await db.database.query(
        'messages',
        where: 'id = ?',
        whereArgs: [id],
      );
      expect(persisted.single['status'], 'received');
      expect(persisted.single['local_path'], message.localPath);
      client.close(force: true);
      broadcast.close();
      await LanService.instance.stop();
      LanService.instance.storageDirectoryOverride = null;
      ConversationStore.reset();
      DatabaseService.instance = null;
      await db.close();
      await dir.delete(recursive: true);
    },
  );
}
