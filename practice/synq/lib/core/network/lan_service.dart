import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/chat.dart';
import '../models/message.dart';
import '../models/user_profile.dart';
import '../store/conversation_store.dart';
import '../store/database_service.dart';
import '../store/shared_storage.dart';

/// Foreground-only LAN discovery and file transfer. Each file/recipient has
/// its own request and conversation record.
class LanService {
  static final instance = LanService._();
  LanService._();

  static const _discoveryPort = 45981;
  static const _networkChannel = MethodChannel('synq/network');
  final Set<String> _broadcasts = {};
  List<String> localAddresses = [];
  bool _announcing = false;
  final Map<String, _Peer> _peers = {};
  final Map<String, HttpClient> _clients = {};
  final Map<String, Completer<bool>> _offers = {};
  final Map<String, _Incoming> _incoming = {};
  final Set<String> _cancelledIncoming = {};
  final Set<String> _activeIncoming = {};
  final Set<String> _cancelledOutgoing = {};
  final Map<String, String> _failureReasons = {};
  String? failureReason(String messageId) => _failureReasons[messageId];
  RawDatagramSocket? _discovery;
  HttpServer? _server;
  Timer? _timer;
  String _deviceId = '';
  Future<void>? _starting;
  bool _stopped = true;
  static const _heartbeatInterval = Duration(seconds: 3);
  static const _staleAfter = Duration(seconds: 12);
  static const _reconnectWindow = Duration(seconds: 30);
  @visibleForTesting
  Directory? storageDirectoryOverride;
  @visibleForTesting
  int? get serverPort => _server?.port;
  bool get isRunning => _server != null && _discovery != null;
  void rescan() => unawaited(_announce());

  Future<void> start(String deviceId) async {
    _deviceId = deviceId;
    _stopped = false;
    _timer ??= Timer.periodic(_heartbeatInterval, (_) => unawaited(_tick()));
    await _ensureRunning();
    unawaited(_announce());
  }

  Future<void> _tick() async {
    if (_stopped) return;
    try {
      await _ensureRunning();
    } catch (error) {
      debugPrint('SYNQ networking: recovery failed: $error');
    }
    await _announce();
    _updatePeerStates(DateTime.now());
  }

  Future<void> _ensureRunning() {
    if (_stopped || isRunning) return Future.value();
    final existing = _starting;
    if (existing != null) return existing;
    final future = _openMissingSockets();
    _starting = future;
    return future.whenComplete(() {
      if (identical(_starting, future)) _starting = null;
    });
  }

  Future<void> _openMissingSockets() async {
    if (_server == null) {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      if (_stopped) {
        await server.close(force: true);
        return;
      }
      _server = server;
      debugPrint('SYNQ networking: TCP server listening on ${server.port}');
      server.listen(
        _handleRequest,
        onError: (Object error) {
          debugPrint('SYNQ networking: TCP server error: $error');
          if (identical(_server, server)) {
            _server = null;
            unawaited(server.close());
          }
        },
        onDone: () {
          if (identical(_server, server)) _server = null;
          debugPrint('SYNQ networking: TCP server stopped');
        },
      );
    }
    if (_discovery == null) {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _discoveryPort,
        reuseAddress: true,
      );
      if (_stopped) {
        socket.close();
        return;
      }
      socket.broadcastEnabled = true;
      _discovery = socket;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await _networkChannel.invokeMethod<void>('acquire');
        } catch (error) {
          debugPrint('SYNQ discovery: Wi-Fi lock unavailable: $error');
        }
      }
      socket.listen(
        (event) {
          if (event != RawSocketEvent.read) return;
          final packet = socket.receive();
          if (packet != null) _onAnnouncement(packet);
        },
        onError: (Object error) {
          debugPrint('SYNQ discovery: socket error: $error');
          if (identical(_discovery, socket)) {
            _discovery = null;
            socket.close();
          }
        },
        onDone: () {
          if (identical(_discovery, socket)) _discovery = null;
          debugPrint('SYNQ discovery: socket closed');
        },
      );
      debugPrint('SYNQ discovery: listening on UDP $_discoveryPort');
    }
  }

  Future<void> resume() async {
    if (_stopped) return;
    debugPrint('SYNQ lifecycle: resumed, checking peers and network resources');
    final now = DateTime.now();
    for (final entry in _peers.entries) {
      if (ConversationStore.availabilityFor(entry.key) !=
          PeerAvailability.disconnected) {
        entry.value.checkingSince = now;
        _setAvailability(entry.key, PeerAvailability.checking);
      }
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _networkChannel.invokeMethod<void>('acquire');
      } catch (error) {
        debugPrint('SYNQ discovery: Wi-Fi lock recovery failed: $error');
      }
    }
    await _tick();
  }

  List<int> _announcement({bool reply = false}) => utf8.encode(
    jsonEncode({
      'app': 'synq1',
      'id': _deviceId,
      'name': UserProfile.displayName,
      'port': _server!.port,
      'reply': reply,
    }),
  );

  Future<void> _announce() async {
    if (UserProfile.displayName.isEmpty || _server == null) return;
    if (_announcing) return;
    _announcing = true;
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final interfaces =
            await _networkChannel.invokeListMethod<dynamic>('interfaces') ?? [];
        final addresses = <String>[];
        final broadcasts = <String>{};
        for (final entry in interfaces) {
          if (entry is Map && entry['address'] is String) {
            addresses.add(entry['address'] as String);
          }
          if (entry is Map && entry['broadcast'] is String) {
            broadcasts.add(entry['broadcast'] as String);
          }
        }
        addresses.sort();
        if (!listEquals(localAddresses, addresses)) {
          debugPrint(
            'SYNQ discovery: local IPv4 $addresses, broadcasts $broadcasts',
          );
          localAddresses = addresses;
          final now = DateTime.now();
          for (final entry in _peers.entries) {
            if (ConversationStore.availabilityFor(entry.key) ==
                PeerAvailability.connected) {
              entry.value.checkingSince = now;
              _setAvailability(entry.key, PeerAvailability.checking);
            }
          }
          ConversationStore.changed();
        }
        _broadcasts
          ..clear()
          ..addAll(broadcasts);
      } else {
        final interfaces = await NetworkInterface.list(
          type: InternetAddressType.IPv4,
        );
        localAddresses = interfaces
            .expand((i) => i.addresses)
            .where((a) => !a.isLoopback && !a.isLinkLocal)
            .map((a) => a.address)
            .toList();
      }
      if (_server == null || _discovery == null) return;
      final data = _announcement();
      for (final address in {..._broadcasts, '255.255.255.255'}) {
        try {
          _discovery!.send(data, InternetAddress(address), _discoveryPort);
        } catch (error) {
          debugPrint('SYNQ discovery: broadcast to $address failed: $error');
        }
      }
      for (final address in _peers.values.map((peer) => peer.address).toSet()) {
        try {
          _discovery!.send(data, address, _discoveryPort);
        } catch (error) {
          debugPrint(
            'SYNQ discovery: probe to ${address.address} failed: $error',
          );
        }
      }
    } catch (error) {
      debugPrint('SYNQ discovery: interface scan failed: $error');
    } finally {
      _announcing = false;
    }
  }

  @visibleForTesting
  void updatePeerStates(DateTime now) => _updatePeerStates(now);

  void _updatePeerStates(DateTime now) {
    for (final entry in _peers.entries) {
      final id = entry.key, peer = entry.value;
      final state = ConversationStore.availabilityFor(id);
      if (state == PeerAvailability.connected &&
          now.difference(peer.seen) >= _staleAfter) {
        peer.checkingSince = now;
        debugPrint(
          'SYNQ discovery: $id last seen ${peer.seen.toIso8601String()}, checking connection',
        );
        _setAvailability(id, PeerAvailability.checking);
      } else if (state == PeerAvailability.checking &&
          peer.checkingSince != null &&
          now.difference(peer.checkingSince!) >= _reconnectWindow) {
        debugPrint(
          'SYNQ discovery: $id expired, last seen ${peer.seen.toIso8601String()}',
        );
        _setAvailability(id, PeerAvailability.disconnected);
      }
    }
  }

  Future<bool> connectByIp(String input) async {
    final address = InternetAddress.tryParse(input.trim());
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        address.isMulticast ||
        address.isLoopback ||
        address.isLinkLocal ||
        address.address == '0.0.0.0' ||
        localAddresses.contains(address.address)) {
      throw const FormatException(
        'Enter the other device’s local IPv4 address.',
      );
    }
    if (_discovery == null || _server == null) {
      throw StateError(
        'Discovery is unavailable. Reopen SYNQ and check network access.',
      );
    }
    debugPrint(
      'SYNQ discovery: manual probe to ${address.address}:$_discoveryPort',
    );
    final started = DateTime.now();
    _discovery!.send(_announcement(), address, _discoveryPort);
    while (DateTime.now().difference(started) < const Duration(seconds: 5)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (_peers.values.any(
        (peer) =>
            peer.address.address == address.address &&
            peer.seen.isAfter(started),
      )) {
        return true;
      }
    }
    return false;
  }

  void _onAnnouncement(Datagram packet) {
    try {
      if (packet.data.length > 2048) return;
      final data = jsonDecode(utf8.decode(packet.data)) as Map<String, dynamic>;
      final id = data['id'];
      final name = data['name'];
      final port = data['port'];
      if (data['app'] != 'synq1' ||
          id is! String ||
          id.length > 128 ||
          id.isEmpty ||
          id == _deviceId ||
          name is! String ||
          name.trim().isEmpty ||
          name.length > 100 ||
          RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(name) ||
          port is! int ||
          port < 1 ||
          port > 65535) {
        return;
      }
      final old = _peers[id];
      final now = DateTime.now();
      _peers[id] = _Peer(packet.address, port, now);
      if (data['reply'] == true) {
        debugPrint(
          'SYNQ discovery: response from $id at ${packet.address.address}, last seen ${now.toIso8601String()}',
        );
      }
      if (old == null || old.address != packet.address || old.port != port) {
        debugPrint(
          'SYNQ discovery: peer $id at ${packet.address.address}:$port',
        );
      }
      if (data['reply'] != true &&
          _server != null &&
          UserProfile.displayName.isNotEmpty) {
        try {
          _discovery?.send(
            _announcement(reply: true),
            packet.address,
            packet.port,
          );
        } catch (error) {
          debugPrint(
            'SYNQ discovery: reply to ${packet.address.address} failed: $error',
          );
        }
      }
      if (old == null ||
          old.address != packet.address ||
          old.port != port ||
          !ConversationStore.devices.any(
            (d) => d.id == id && d.name == name && d.isAvailable,
          )) {
        final device = NearbyDevice(
          id: id,
          name: name,
          initials: name[0].toUpperCase(),
          deviceType: 'SYNQ device',
          isAvailable: true,
        );
        final index = ConversationStore.devices.indexWhere((d) => d.id == id);
        if (index < 0) {
          ConversationStore.devices.add(device);
        } else {
          ConversationStore.devices[index] = device;
        }
        DatabaseService.instance?.saveDevice(
          id: id,
          name: name,
          initials: device.initials,
          deviceType: device.deviceType,
        );
        _setAvailability(id, PeerAvailability.connected);
      }
    } catch (_) {
      // Ignore unrelated or malformed broadcasts.
    }
  }

  void _setAvailability(String id, PeerAvailability state) {
    final previous = ConversationStore.availabilityFor(id);
    final available = state == PeerAvailability.connected;
    ConversationStore.setAvailability(id, state);
    if (previous != state) {
      debugPrint('SYNQ discovery: $id ${previous.name} -> ${state.name}');
    }
    final i = ConversationStore.devices.indexWhere((d) => d.id == id);
    if (i >= 0) {
      final d = ConversationStore.devices[i];
      ConversationStore.devices[i] = NearbyDevice(
        id: d.id,
        name: d.name,
        initials: d.initials,
        deviceType: d.deviceType,
        isAvailable: available,
      );
    }
    final c = ConversationStore.chats.indexWhere((chat) => chat.id == id);
    if (c >= 0) {
      final chat = ConversationStore.chats[c];
      ConversationStore.chats[c] = Chat(
        id: chat.id,
        name: chat.name,
        initials: chat.initials,
        lastFileName: chat.lastFileName,
        time: chat.time,
        isNearby: available,
        unreadCount: chat.unreadCount,
      );
    }
    ConversationStore.changed();
  }

  String _token() {
    final random = Random.secure();
    return List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  Future<void> send(
    String recipientId,
    String filePath, {
    String? fileName,
  }) async {
    final device = ConversationStore.devices
        .where((d) => d.id == recipientId)
        .firstOrNull;
    final name = fileName ?? p.basename(filePath);
    final source = await SharedStorage.openRead(filePath);
    final size = source.size ?? 0;
    await SharedStorage.close(source);
    final now = DateTime.now();
    final message = Message(
      id: _token(),
      isOutgoing: true,
      fileName: name,
      fileSize: '$size bytes',
      fileExt: p.extension(name).replaceFirst('.', ''),
      time:
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
      timestamp: now,
      localPath: filePath,
      status: TransferStatus.sending,
    );
    await ConversationStore.addOutgoing(
      recipientId,
      message,
      name: device?.name ?? recipientId,
      initials: device?.initials,
    );
    unawaited(_sendExisting(recipientId, message));
  }

  Future<void> retry(String recipientId, Message message) async {
    if (!message.isOutgoing || _clients.containsKey(message.id)) return;
    _failureReasons.remove(message.id);
    await ConversationStore.updateMessage(
      recipientId,
      message.copyWith(status: TransferStatus.sending, progress: 0),
    );
    unawaited(
      _sendExisting(
        recipientId,
        message.copyWith(status: TransferStatus.sending, progress: 0),
      ),
    );
  }

  void cancel(String messageId) {
    if (_clients.containsKey(messageId)) _cancelledOutgoing.add(messageId);
    _clients.remove(messageId)?.close(force: true);
    if (_activeIncoming.contains(messageId) ||
        _incoming.values.any((entry) => entry.message.id == messageId)) {
      _cancelledIncoming.add(messageId);
    }
    final offer = _offers[messageId];
    if (offer != null && !offer.isCompleted) offer.complete(false);
  }

  void accept(String messageId) {
    final offer = _offers[messageId];
    if (offer != null && !offer.isCompleted) offer.complete(true);
  }

  Future<void> _sendExisting(String recipientId, Message message) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..findProxy = (_) => 'DIRECT';
    _clients[message.id] = client;
    var current = message;
    StorageHandle? source;
    try {
      final peer = _peers[recipientId];
      if (peer == null) {
        throw StateError(
          'The recipient is disconnected. Reconnect both devices and retry.',
        );
      }
      if (message.localPath == null ||
          !await SharedStorage.exists(message.localPath!)) {
        throw StateError(
          'The local file is unavailable. Choose the file again.',
        );
      }
      source = await SharedStorage.openRead(message.localPath!);
      final file = File(source.path);
      final length = source.size!;
      final base = Uri(
        scheme: 'http',
        host: peer.address.address,
        port: peer.port,
      );
      debugPrint(
        'SYNQ transfer: connecting to ${peer.address.address}:${peer.port}',
      );
      final offer = await client.postUrl(base.replace(path: '/offer'));
      offer.headers.contentType = ContentType.json;
      final offerBytes = utf8.encode(
        jsonEncode({
          'sender': _deviceId,
          'id': message.id,
          'name': message.fileName,
          'size': length,
        }),
      );
      offer.contentLength = offerBytes.length;
      offer.add(offerBytes);
      final response = await offer.close().timeout(const Duration(minutes: 2));
      final reply = await utf8.decoder.bind(response).join();
      if (response.statusCode != 200) {
        throw StateError(
          'The request was declined or expired. Ask the recipient to open SYNQ, then retry.',
        );
      }
      final result = jsonDecode(reply) as Map<String, dynamic>;
      if (result['alreadyReceived'] == true) {
        current = current.copyWith(
          status: TransferStatus.delivered,
          progress: 1,
        );
        return;
      }
      final token = result['token'] as String;
      final upload = await client.postUrl(
        base.replace(path: '/upload', queryParameters: {'token': token}),
      );
      upload.contentLength = length;
      var sent = 0;
      final watch = Stopwatch()..start();
      var lastUi = 0;
      var lastDb = 0;
      var progressWrites = 0;
      await upload.addStream(
        file.openRead().map((chunk) {
          sent += chunk.length;
          final elapsed = watch.elapsedMilliseconds;
          if (elapsed - lastUi >= 150) {
            lastUi = elapsed;
            final persist = elapsed - lastDb >= 1500;
            if (persist) {
              lastDb = elapsed;
              progressWrites++;
            }
            current = current.copyWith(
              progress: length == 0 ? 0 : sent / length,
            );
            ConversationStore.reportProgress(
              recipientId,
              current,
              persist: persist,
            );
          }
          return chunk;
        }),
      );
      final saveStarted = watch.elapsedMilliseconds;
      final receipt = await upload.close().timeout(const Duration(minutes: 2));
      final receiptBody = await utf8.decoder.bind(receipt).join();
      if (receipt.statusCode != 200 || receiptBody != 'received') {
        throw StateError(
          'The recipient did not confirm receipt. Check the conversation and retry.',
        );
      }
      current = current.copyWith(status: TransferStatus.delivered, progress: 1);
      debugPrint(
        'SYNQ transfer: sent $sent bytes in ${watch.elapsedMilliseconds} ms; ${(sent / 1000000 / (watch.elapsedMilliseconds / 1000)).toStringAsFixed(2)} MB/s; progress writes requested $progressWrites; explicit network flushes 0; receipt ${watch.elapsedMilliseconds - saveStarted} ms',
      );
    } catch (error) {
      debugPrint('SYNQ transfer: ${message.id} failed: $error');
      _failureReasons[message.id] = _cancelledOutgoing.remove(message.id)
          ? 'Transfer cancelled. You can retry from the beginning.'
          : error is StateError
          ? error.message.toString()
          : 'Connection lost or transfer failed. Check both devices and retry.';
      current = current.copyWith(status: TransferStatus.failed);
    } finally {
      _clients.remove(message.id);
      _cancelledOutgoing.remove(message.id);
      client.close(force: true);
      if (source != null) await SharedStorage.close(source);
      await ConversationStore.updateMessage(recipientId, current);
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (request.method != 'POST') {
        request.response.statusCode = 405;
        return;
      }
      if (request.uri.path == '/offer') {
        if (request.contentLength < 0 || request.contentLength > 4096) {
          request.response.statusCode = 400;
          return;
        }
        final data = jsonDecode(
          await utf8.decoder.bind(request).join(),
        ) as Map<String, dynamic>;
        final sender = data['sender'];
        final id = data['id'];
        final name = data['name'];
        final size = data['size'];
        if (sender is! String ||
            id is! String ||
            !RegExp(r'^[a-f0-9]{48}$').hasMatch(id) ||
            name is! String ||
            name.isEmpty ||
            name.length > 255 ||
            name.contains('\u0000') ||
            size is! int ||
            size < 0 ||
            _peers[sender]?.address.address !=
                request.connectionInfo?.remoteAddress.address) {
          request.response.statusCode = 400;
          return;
        }
        final device = ConversationStore.devices
            .where((d) => d.id == sender)
            .firstOrNull;
        if (device == null ||
            _offers.containsKey(id) ||
            _offers.length + _incoming.length >= 32) {
          request.response.statusCode = 409;
          return;
        }
        final safeName = name;
        if (safeName == '.' ||
            safeName == '..' ||
            safeName.trim().isEmpty ||
            utf8.encode(safeName).length > 180 ||
            RegExp(r'[\\/\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]')
                .hasMatch(safeName)) {
          request.response.statusCode = 400;
          return;
        }
        final existing = ConversationStore.messagesFor(sender)
            .where((m) => m.id == id)
            .firstOrNull;
        if (existing != null &&
            (existing.isOutgoing ||
                existing.fileName != safeName ||
                existing.fileSize != '$size bytes')) {
          request.response.statusCode = 409;
          return;
        }
        if (existing?.status == TransferStatus.received &&
            existing?.localPath != null &&
            await SharedStorage.exists(existing!.localPath!, size: size)) {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode({'alreadyReceived': true}));
          return;
        }
        if (existing != null &&
            existing.status != TransferStatus.failed &&
            existing.status != TransferStatus.interrupted &&
            existing.status != TransferStatus.received) {
          request.response.statusCode = 409;
          return;
        }
        final now = DateTime.now();
        final message =
            existing?.copyWith(
              status: TransferStatus.readyToReceive,
              progress: 0,
            ) ??
            Message(
              id: id,
              isOutgoing: false,
              fileName: safeName,
              fileSize: '$size bytes',
              fileExt: p.extension(safeName).replaceFirst('.', ''),
              time:
                  '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
              timestamp: now,
              status: TransferStatus.readyToReceive,
            );
        final decision = Completer<bool>();
        _offers[id] = decision;
        if (existing == null) {
          await ConversationStore.addOutgoing(
            sender,
            message,
            name: device.name,
            initials: device.initials,
          );
        } else {
          await ConversationStore.updateMessage(sender, message);
        }
        final accepted = await decision.future.timeout(
          const Duration(seconds: 110),
          onTimeout: () => false,
        );
        _offers.remove(id);
        if (!accepted) {
          await ConversationStore.updateMessage(
            sender,
            message.copyWith(status: TransferStatus.failed),
          );
          request.response.statusCode = 408;
          return;
        }
        final token = _token();
        _incoming[token] = _Incoming(
          sender,
          message,
          size,
          request.connectionInfo!.remoteAddress.address,
        );
        Timer(const Duration(minutes: 2), () {
          final pending = _incoming.remove(token);
          if (pending != null) {
            ConversationStore.updateMessage(
              pending.sender,
              pending.message.copyWith(status: TransferStatus.failed),
            );
          }
        });
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'token': token}));
      } else if (request.uri.path == '/upload') {
        final token = request.uri.queryParameters['token'];
        final incoming = token == null ? null : _incoming[token];
        if (incoming == null ||
            incoming.address != request.connectionInfo?.remoteAddress.address ||
            request.contentLength != incoming.size) {
          request.response.statusCode = 400;
          return;
        }
        _incoming.remove(token);
        _activeIncoming.add(incoming.message.id);
        final directory = Directory(
          p.join(
            (storageDirectoryOverride ??
                    await getApplicationDocumentsDirectory())
                .path,
            'received',
          ),
        );
        Directory? fileDirectory;
        File? destination;
        File? temporary;
        StorageHandle? shared;
        var count = 0;
        final watch = Stopwatch()..start();
        var lastUi = 0;
        var lastDb = 0;
        var progressWrites = 0;
        var current = incoming.message.copyWith(
          status: TransferStatus.sending,
          progress: 0,
        );
        await ConversationStore.updateMessage(incoming.sender, current);
        IOSink? sink;
        var published = false;
        try {
          if (storageDirectoryOverride == null &&
              await SharedStorage.supported) {
            shared = await SharedStorage.create(incoming.message.fileName);
            sink = File(shared.path).openWrite();
          } else {
            await directory.create(recursive: true);
            fileDirectory = Directory(p.join(directory.path, _token()));
            await fileDirectory.create(recursive: true);
            destination = File(
              p.join(fileDirectory.path, incoming.message.fileName),
            );
            temporary = File('${destination.path}.part');
            sink = temporary.openWrite();
          }
          await sink.addStream(
            request.map((chunk) {
              if (_cancelledIncoming.remove(incoming.message.id)) {
                throw StateError('Transfer cancelled');
              }
              count += chunk.length;
              if (count > incoming.size) {
                throw StateError('Unexpected file size');
              }
              final elapsed = watch.elapsedMilliseconds;
              if (elapsed - lastUi >= 150) {
                lastUi = elapsed;
                final persist = elapsed - lastDb >= 1500;
                if (persist) {
                  lastDb = elapsed;
                  progressWrites++;
                }
                current = current.copyWith(
                  progress: incoming.size == 0 ? 0 : count / incoming.size,
                );
                ConversationStore.reportProgress(
                  incoming.sender,
                  current,
                  persist: persist,
                );
              }
              return chunk;
            }),
          );
          final saveStarted = watch.elapsedMilliseconds;
          await sink.flush();
          await sink.close();
          if (_cancelledIncoming.remove(incoming.message.id)) {
            throw StateError('Transfer cancelled');
          }
          if (count != incoming.size) throw StateError('Incomplete file');
          if (shared != null) {
            await SharedStorage.publish(shared);
            published = true;
          } else {
            await temporary!.rename(destination!.path);
          }
          await ConversationStore.updateMessage(
            incoming.sender,
            current.copyWith(
              status: TransferStatus.received,
              progress: 1,
              localPath: shared?.uri ?? destination!.path,
            ),
          );
          request.response.write('received');
          debugPrint(
            'SYNQ transfer: received $count bytes in ${watch.elapsedMilliseconds} ms; ${(count / 1000000 / (watch.elapsedMilliseconds / 1000)).toStringAsFixed(2)} MB/s; progress writes requested $progressWrites; final save ${watch.elapsedMilliseconds - saveStarted} ms',
          );
        } catch (error) {
          debugPrint('SYNQ transfer: incoming upload failed: $error');
          try {
            await sink?.close();
          } catch (_) {}
          if (shared != null && !published) {
            try {
              await SharedStorage.discard(shared);
            } catch (_) {}
          }
          if (temporary != null && await temporary.exists()) {
            await temporary.delete();
          }
          if (destination != null && await destination.exists()) {
            await destination.delete();
          }
          if (fileDirectory != null && await fileDirectory.exists()) {
            await fileDirectory.delete();
          }
          _failureReasons[incoming.message.id] = 'Could not save the file. Check storage space and permissions, then ask the sender to retry.';
          await ConversationStore.updateMessage(
            incoming.sender,
            current.copyWith(status: TransferStatus.failed),
          );
          request.response.statusCode = 500;
        } finally {
          _activeIncoming.remove(incoming.message.id);
          _cancelledIncoming.remove(incoming.message.id);
        }
      } else {
        request.response.statusCode = 404;
      }
    } catch (error) {
      debugPrint('SYNQ transfer: request failed: $error');
      request.response.statusCode = 500;
    } finally {
      await request.response.close();
    }
  }

  Future<void> stop() async {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
    try {
      await _starting;
    } catch (_) {}
    _discovery?.close();
    _discovery = null;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _networkChannel.invokeMethod<void>('release');
      } catch (_) {}
    }
    for (final offer in _offers.values) {
      if (!offer.isCompleted) offer.complete(false);
    }
    _offers.clear();
    _incoming.clear();
    for (final client in _clients.values) {
      client.close(force: true);
    }
    _clients.clear();
    _cancelledIncoming.clear();
    _activeIncoming.clear();
    _cancelledOutgoing.clear();
    _failureReasons.clear();
    await _server?.close(force: true);
    _server = null;
    _peers.clear();
  }
}

class _Peer {
  _Peer(this.address, this.port, this.seen);
  final InternetAddress address;
  final int port;
  final DateTime seen;
  DateTime? checkingSince;
}

class _Incoming {
  _Incoming(this.sender, this.message, this.size, this.address);
  final String sender;
  final Message message;
  final int size;
  final String address;
}
