import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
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
      await ConversationStore.setTrust('sender-id', true);
      final autoOffer = await client.postUrl(uri.replace(path: '/offer'));
      final autoBody = utf8.encode(
        jsonEncode({
          'sender': 'sender-id',
          'id': 'f' * 48,
          'name': 'automatic.txt',
          'size': bytes.length,
        }),
      );
      autoOffer.contentLength = autoBody.length;
      autoOffer.add(autoBody);
      final autoResponse = await autoOffer.close().timeout(
        const Duration(seconds: 10),
      );
      expect(autoResponse.statusCode, 200);
      final autoToken =
          (jsonDecode(await utf8.decoder.bind(autoResponse).join())
                  as Map<String, dynamic>)['token']
              as String;
      final autoUpload = await client.postUrl(
        uri.replace(path: '/upload', queryParameters: {'token': autoToken}),
      );
      autoUpload.contentLength = bytes.length;
      autoUpload.add(bytes);
      final autoReceipt = await autoUpload.close().timeout(
        const Duration(seconds: 10),
      );
      expect(await utf8.decoder.bind(autoReceipt).join(), 'received');
      expect(
        ConversationStore.messagesFor('sender-id').last.status,
        TransferStatus.received,
      );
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
  test('parallel ranges reconstruct and verify before receipt', () async {
    final dir = await Directory.systemTemp.createTemp('synq_parallel_test_');
    final db = await DatabaseService.open(
      databasePath: p.join(dir.path, 'synq.db'),
    );
    DatabaseService.instance = db;
    await ConversationStore.load(db);
    UserProfile.displayName = 'Receiver';
    LanService.instance.storageDirectoryOverride = dir;
    await LanService.instance.start('receiver-parallel');
    final broadcast = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    broadcast.send(
      utf8.encode(
        jsonEncode({
          'app': 'synq1',
          'id': 'parallel-peer',
          'name': 'Sender',
          'port': 12345,
        }),
      ),
      InternetAddress.loopbackIPv4,
      45981,
    );
    await waitFor(
      () => ConversationStore.devices.any(
        (device) => device.id == 'parallel-peer',
      ),
    );
    final client = HttpClient();
    final uri = Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: LanService.instance.serverPort,
    );
    final bytes = List<int>.generate(100003, (i) => (i * 31) % 256);
    final id = 'b' * 48;
    final offer = await client.postUrl(uri.replace(path: '/offer'));
    final body = utf8.encode(
      jsonEncode({
        'sender': 'parallel-peer',
        'id': id,
        'name': 'large.bin',
        'size': bytes.length,
      }),
    );
    offer.contentLength = body.length;
    offer.add(body);
    final pending = offer.close();
    await waitFor(
      () => ConversationStore.messagesFor('parallel-peer').isNotEmpty,
    );
    LanService.instance.accept(id);
    final response = await pending;
    final data = jsonDecode(
      await utf8.decoder.bind(response).join(),
    ) as Map<String, dynamic>;
    expect(data['parallel'], 1);
    final token = data['token'] as String;
    Future<HttpClientResponse> send(
      String action,
      Map<String, String> query, [
      List<int> body = const [],
    ]) async {
      final request = await client.postUrl(
        uri.replace(
          path: '/parallel',
          queryParameters: {'token': token, 'action': action, ...query},
        ),
      );
      request.contentLength = body.length;
      request.add(body);
      return request.close();
    }

    var result = await send('init', {'count': '4'});
    expect(result.statusCode, 200);
    await result.drain<void>();
    final incomplete = await send('finish', {
      'sha256': sha256.convert(bytes).toString(),
    });
    expect(incomplete.statusCode, 409);
    await incomplete.drain<void>();
    await Future.wait(
      List.generate(4, (i) async {
        final start = bytes.length * i ~/ 4;
        final end = bytes.length * (i + 1) ~/ 4;
        final response = await send('range', {
          'index': '$i',
        }, bytes.sublist(start, end));
        expect(response.statusCode, 200);
        await response.drain<void>();
      }),
    );
    result = await send('finish', {'sha256': sha256.convert(bytes).toString()});
    expect(result.statusCode, 200);
    expect(await utf8.decoder.bind(result).join(), 'received');
    final message = ConversationStore.messagesFor('parallel-peer').single;
    expect(message.status, TransferStatus.received);
    expect(message.averageBytesPerSec, greaterThan(0));
    expect(await File(message.localPath!).readAsBytes(), bytes);
    final badOffer = await client.postUrl(uri.replace(path: '/offer'));
    final badId = 'c' * 48;
    final badBody = utf8.encode(
      jsonEncode({
        'sender': 'parallel-peer',
        'id': badId,
        'name': 'bad.bin',
        'size': bytes.length,
      }),
    );
    badOffer.contentLength = badBody.length;
    badOffer.add(badBody);
    final badPending = badOffer.close();
    await waitFor(
      () => ConversationStore.messagesFor('parallel-peer').length == 2,
    );
    LanService.instance.accept(badId);
    final badResponse = await badPending;
    final badToken =
        (jsonDecode(await utf8.decoder.bind(badResponse).join())
                as Map<String, dynamic>)['token']
            as String;
    Future<HttpClientResponse> badSend(
      String action,
      Map<String, String> query, [
      List<int> body = const [],
    ]) async {
      final request = await client.postUrl(
        uri.replace(
          path: '/parallel',
          queryParameters: {'token': badToken, 'action': action, ...query},
        ),
      );
      request.contentLength = body.length;
      request.add(body);
      return request.close();
    }

    final badInit = await badSend('init', {'count': '1'});
    expect(badInit.statusCode, 200);
    await badInit.drain<void>();
    final badRange = await badSend('range', {'index': '0'}, bytes);
    expect(badRange.statusCode, 200);
    await badRange.drain<void>();
    final badFinish = await badSend('finish', {'sha256': '0' * 64});
    expect(badFinish.statusCode, 500);
    await badFinish.drain<void>();
    expect(
      ConversationStore.messagesFor('parallel-peer')
          .where((m) => m.id == badId)
          .single
          .status,
      TransferStatus.failed,
    );
    client.close(force: true);
    broadcast.close();
    await LanService.instance.stop();
    LanService.instance.storageDirectoryOverride = null;
    ConversationStore.reset();
    DatabaseService.instance = null;
    await db.close();
    await dir.delete(recursive: true);
  });

  test(
    'shared storage publishes only after the streamed digest matches',
    () async {
      final dir = await Directory.systemTemp.createTemp('synq_shared_verify_');
      final db = await DatabaseService.open(
        databasePath: p.join(dir.path, 'synq.db'),
      );
      DatabaseService.instance = db;
      await ConversationStore.load(db);
      UserProfile.displayName = 'Receiver';
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const storage = MethodChannel('synq/storage');
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final pending = File(p.join(dir.path, 'pending.bin'));
      var published = 0;
      var discarded = 0;
      messenger.setMockMethodCallHandler(paths, (call) async => dir.path);
      messenger.setMockMethodCallHandler(storage, (call) async {
        switch (call.method) {
          case 'supported':
            return true;
          case 'create':
            return {
              'path': pending.path,
              'uri': 'content://synq/received',
              'handle': 'pending',
            };
          case 'copyAndHash':
            final args = Map<String, dynamic>.from(call.arguments as Map);
            final data = await File(args['source'] as String).readAsBytes();
            await File(args['destination'] as String).writeAsBytes(data);
            return sha256.convert(data).toString();
          case 'publish':
            published++;
            return null;
          case 'delete':
            discarded++;
            if (await pending.exists()) await pending.delete();
            return null;
          default:
            return null;
        }
      });
      LanService.instance.storageDirectoryOverride = null;
      await LanService.instance.start('shared-receiver');
      final broadcast = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      broadcast.send(
        utf8.encode(
          jsonEncode({
            'app': 'synq1',
            'id': 'shared-sender',
            'name': 'Sender',
            'port': 12345,
          }),
        ),
        InternetAddress.loopbackIPv4,
        45981,
      );
      await waitFor(
        () => ConversationStore.devices.any(
          (device) => device.id == 'shared-sender',
        ),
      );
      final client = HttpClient();
      final uri = Uri(
        scheme: 'http',
        host: '127.0.0.1',
        port: LanService.instance.serverPort,
      );
      final bytes = List<int>.generate(100003, (i) => i % 251);
      Future<void> transfer(String id, String hash) async {
        final offer = await client.postUrl(uri.replace(path: '/offer'));
        final body = utf8.encode(
          jsonEncode({
            'sender': 'shared-sender',
            'id': id,
            'name': 'photo.jpg',
            'size': bytes.length,
          }),
        );
        offer.contentLength = body.length;
        offer.add(body);
        final response = offer.close();
        await waitFor(
          () =>
              ConversationStore.messagesFor('shared-sender')
                  .any((m) => m.id == id),
        );
        LanService.instance.accept(id);
        final token =
            (jsonDecode(await utf8.decoder.bind(await response).join())
                    as Map<String, dynamic>)['token']
                as String;
        Future<HttpClientResponse> send(
          String action,
          Map<String, String> query, [
          List<int> data = const [],
        ]) async {
          final req = await client.postUrl(
            uri.replace(
              path: '/parallel',
              queryParameters: {'token': token, 'action': action, ...query},
            ),
          );
          req.contentLength = data.length;
          req.add(data);
          return req.close();
        }

        final init = await send('init', {'count': '1'});
        expect(init.statusCode, 200);
        await init.drain<void>();
        final range = await send('range', {'index': '0'}, bytes);
        expect(range.statusCode, 200);
        await range.drain<void>();
        final finish = await send('finish', {'sha256': hash});
        expect(
          finish.statusCode,
          hash == sha256.convert(bytes).toString() ? 200 : 500,
        );
        await finish.drain<void>();
      }

      await transfer('d' * 48, sha256.convert(bytes).toString());
      expect(published, 1);
      expect(await pending.readAsBytes(), bytes);
      await transfer('e' * 48, '0' * 64);
      expect(published, 1);
      expect(discarded, 1);
      expect(await pending.exists(), isFalse);
      client.close(force: true);
      broadcast.close();
      await LanService.instance.stop();
      messenger.setMockMethodCallHandler(storage, null);
      messenger.setMockMethodCallHandler(paths, null);
      debugDefaultTargetPlatformOverride = null;
      ConversationStore.reset();
      DatabaseService.instance = null;
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test(
    'single stream hashes the successful retry without counting old bytes',
    () async {
      final dir = await Directory.systemTemp.createTemp('synq_single_hash_');
      final db = await DatabaseService.open(
        databasePath: p.join(dir.path, 'synq.db'),
      );
      DatabaseService.instance = db;
      await ConversationStore.load(db);
      UserProfile.displayName = 'Sender';
      final peer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final received = <int>[];
      String? digest;
      var attempts = 0;
      peer.listen((request) async {
        if (request.uri.path == '/offer') {
          await request.drain<void>();
          request.response.write(
            jsonEncode({'token': 'test-token', 'parallel': 1}),
          );
        } else if (request.uri.queryParameters['action'] == 'range') {
          attempts++;
          final bytes = await request.fold<List<int>>(
            [],
            (all, part) => all..addAll(part),
          );
          if (attempts == 1) {
            request.response.statusCode = 500;
          } else {
            received.addAll(bytes);
          }
        } else if (request.uri.queryParameters['action'] == 'finish') {
          digest = request.uri.queryParameters['sha256'];
          await request.drain<void>();
          request.response.write('received');
        } else {
          await request.drain<void>();
        }
        await request.response.close();
      });
      await LanService.instance.start('single-sender');
      final broadcast = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      broadcast.send(
        utf8.encode(
          jsonEncode({
            'app': 'synq1',
            'id': 'single-receiver',
            'name': 'Receiver',
            'port': peer.port,
          }),
        ),
        InternetAddress.loopbackIPv4,
        45981,
      );
      await waitFor(
        () => ConversationStore.devices.any(
          (device) => device.id == 'single-receiver',
        ),
      );
      final bytes = List<int>.generate(100003, (i) => i % 251);
      final file = File(p.join(dir.path, 'source.bin'));
      await file.writeAsBytes(bytes);
      await LanService.instance.send('single-receiver', file.path);
      await waitFor(
        () =>
            ConversationStore.messagesFor('single-receiver').single.status ==
            TransferStatus.delivered,
      );
      expect(attempts, 2);
      expect(received, bytes);
      expect(digest, sha256.convert(bytes).toString());
      broadcast.close();
      await LanService.instance.stop();
      await peer.close(force: true);
      ConversationStore.reset();
      DatabaseService.instance = null;
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test('sender uses parallel ranges and waits for verified receipt', () async {
    final dir = await Directory.systemTemp.createTemp('synq_parallel_sender_');
    final db = await DatabaseService.open(
      databasePath: p.join(dir.path, 'synq.db'),
    );
    DatabaseService.instance = db;
    await ConversationStore.load(db);
    UserProfile.displayName = 'Sender';
    final peer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final ranges = <int, Uint8List>{};
    final finishing = Completer<void>();
    final allowReceipt = Completer<void>();
    String? requestedHash;
    var rangeCount = 0;
    peer.listen((request) async {
      if (request.uri.path == '/offer') {
        await request.drain<void>();
        request.response.write(
          jsonEncode({'token': 'test-token', 'parallel': 1}),
        );
      } else if (request.uri.path == '/parallel') {
        final action = request.uri.queryParameters['action'];
        if (action == 'init') {
          rangeCount = int.parse(request.uri.queryParameters['count']!);
          await request.drain<void>();
        } else if (action == 'range') {
          final index = int.parse(request.uri.queryParameters['index']!);
          ranges[index] = (await request.fold<BytesBuilder>(
            BytesBuilder(copy: false),
            (all, part) => all..add(part),
          )).takeBytes();
        } else if (action == 'finish') {
          requestedHash = request.uri.queryParameters['sha256'];
          await request.drain<void>();
          finishing.complete();
          await allowReceipt.future;
          request.response.write('received');
        }
      }
      await request.response.close();
    });
    await LanService.instance.start('sender-parallel');
    final broadcast = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    broadcast.send(
      utf8.encode(
        jsonEncode({
          'app': 'synq1',
          'id': 'parallel-receiver',
          'name': 'Receiver',
          'port': peer.port,
        }),
      ),
      InternetAddress.loopbackIPv4,
      45981,
    );
    await waitFor(
      () => ConversationStore.devices.any(
        (device) => device.id == 'parallel-receiver',
      ),
    );
    final file = File(p.join(dir.path, 'source.bin'));
    final sink = file.openWrite();
    final block = Uint8List.fromList(
      List<int>.generate(1024 * 1024, (i) => (i * 7) % 251),
    );
    for (var i = 0; i < 33; i++) {
      sink.add(block);
    }
    await sink.close();
    await LanService.instance.send('parallel-receiver', file.path);
    await finishing.future.timeout(const Duration(seconds: 90));
    expect(rangeCount, 4);
    expect(ranges.length, 4);
    // Compare the reconstructed bytes in order with the original file.
    final reconstructed = BytesBuilder(copy: false);
    for (var i = 0; i < 4; i++) {
      reconstructed.add(ranges[i]!);
    }
    expect(requestedHash, sha256.convert(reconstructed.takeBytes()).toString());
    expect(
      ConversationStore.messagesFor('parallel-receiver').single.status,
      TransferStatus.sending,
    );
    allowReceipt.complete();
    await waitFor(
      () =>
          ConversationStore.messagesFor('parallel-receiver').single.status ==
          TransferStatus.delivered,
    );
    broadcast.close();
    await LanService.instance.stop();
    await peer.close(force: true);
    ConversationStore.reset();
    DatabaseService.instance = null;
    await db.close();
    await dir.delete(recursive: true);
  });
}
