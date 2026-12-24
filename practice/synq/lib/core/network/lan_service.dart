import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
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
import 'transfer_buffer.dart';

part 'parallel_transfer.dart';

/// Foreground LAN discovery and binary HTTP transfer.
class LanService {
  static final instance = LanService._();
  LanService._();

  static const _discoveryPort = 45981;
  static const _networkChannel = MethodChannel('synq/network');

  /// Experimental sender read size; throughput has not yet been benchmarked.
  @visibleForTesting
  int transferBufferBytes = TransferBuffer.defaultBytes;

  final Set<String> _broadcasts = {};
  List<String> localAddresses = [];
  bool _announcing = false;
  final Map<String, _Peer> _peers = {};
  final Map<String, HttpClient> _clients = {};
  final Map<String, Completer<bool>> _offers = {};
  final Map<String, _Incoming> _incoming = {};
  final Map<String, _ParallelIncoming> _parallel = {};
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
  bool _parallelCleanupDone = false;

  static const _heartbeatInterval = Duration(seconds: 3);
  static const _staleAfter = Duration(seconds: 12);
  static const _reconnectWindow = Duration(seconds: 30);

  @visibleForTesting
  Directory? storageDirectoryOverride;
  int? get serverPort => _server?.port;

  bool get isRunning => _server != null && _discovery != null;
  void rescan() => unawaited(_announce());

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  Future<void> start(String deviceId) async {
    _deviceId = deviceId;
    _stopped = false;
    if (!_parallelCleanupDone) {
      _parallelCleanupDone = true;
      await _cleanupParallelFiles();
    }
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
      debugPrint('SYNQ networking: TCP server on port ${server.port}');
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
      debugPrint('SYNQ discovery: UDP $discoveryPort');
    }
  }

  static int get discoveryPort => _discoveryPort;

  Future<void> resume() async {
    if (_stopped) return;
    debugPrint('SYNQ lifecycle: resumed');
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
    for (final entry in _parallel.entries.toList()) {
      _cancelledIncoming.add(entry.value.incoming.message.id);
      await _disposeParallel(entry.key, entry.value);
    }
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

  // ── Discovery ─────────────────────────────────────────────────────────────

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
          debugPrint('SYNQ discovery: IPv4 $addresses broadcasts $broadcasts');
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
          debugPrint('SYNQ discovery: broadcast $address failed: $error');
        }
      }
      for (final address in _peers.values.map((p) => p.address).toSet()) {
        try {
          _discovery!.send(data, address, _discoveryPort);
        } catch (error) {
          debugPrint('SYNQ discovery: probe ${address.address} failed: $error');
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
        _setAvailability(id, PeerAvailability.checking);
      } else if (state == PeerAvailability.checking &&
          peer.checkingSince != null &&
          now.difference(peer.checkingSince!) >= _reconnectWindow) {
        _setAvailability(id, PeerAvailability.disconnected);
      }
    }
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
      if (data['reply'] != true &&
          _server != null &&
          UserProfile.displayName.isNotEmpty) {
        try {
          _discovery?.send(
            _announcement(reply: true),
            packet.address,
            packet.port,
          );
        } catch (_) {}
      }
      _registerPeer(id, name, packet.address, port, old: old);
    } catch (_) {}
  }

  void _registerPeer(
    String id,
    String name,
    InternetAddress address,
    int port, {
    _Peer? old,
  }) {
    old ??= _peers[id];
    _peers[id] = _Peer(address, port, DateTime.now());
    if (old == null ||
        old.address != address ||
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
        lastText: chat.lastText,
        time: chat.time,
        isNearby: available,
        unreadCount: chat.unreadCount,
      );
    }
    ConversationStore.changed();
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
        'Enter the other device\u2019s local IPv4 address.',
      );
    }
    if (_discovery == null || _server == null) {
      throw StateError(
        'Discovery is unavailable. Reopen SYNQ and check network access.',
      );
    }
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

  String _token() {
    final random = Random.secure();
    return List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  // ── File send (Phase 1 optimised) ─────────────────────────────────────────

  Future<void> send(
    String recipientId,
    String filePath, {
    String? fileName,
    String? caption,
    String? replyToId,
    String? replyToPreview,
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
      messageType: MessageType.file,
      fileName: name,
      fileSize: _formatBytes(size),
      fileExt: p.extension(name).replaceFirst('.', ''),
      time: _hhmm(now),
      timestamp: now,
      localPath: filePath,
      status: TransferStatus.sending,
      deliveryStatus: DeliveryStatus.sending,
      textContent: caption,
      replyToId: replyToId,
      replyToPreview: replyToPreview,
    );
    await ConversationStore.addMessage(
      recipientId,
      message,
      name: device?.name ?? recipientId,
      initials: device?.initials,
    );
    unawaited(_sendFile(recipientId, message));
  }

  Future<void> retry(String recipientId, Message message) async {
    if (!message.isOutgoing || _clients.containsKey(message.id)) return;
    _failureReasons.remove(message.id);
    final reset = message.copyWith(
      status: TransferStatus.sending,
      progress: 0,
      speedBytesPerSec: 0,
      deliveryStatus: DeliveryStatus.sending,
    );
    await ConversationStore.updateMessage(recipientId, reset);
    unawaited(_sendFile(recipientId, reset));
  }

  void cancel(String messageId) {
    if (_parallel.values.any(
      (session) =>
          session.incoming.message.id == messageId && session.finalizing,
    )) {
      unawaited(SharedStorage.cancelCopy(messageId));
    }
    if (_clients.containsKey(messageId)) _cancelledOutgoing.add(messageId);
    _clients.remove(messageId)?.close(force: true);
    if (_activeIncoming.contains(messageId) ||
        _incoming.values.any((e) => e.message.id == messageId)) {
      _cancelledIncoming.add(messageId);
    }
    final offer = _offers[messageId];
    if (offer != null && !offer.isCompleted) offer.complete(false);
  }

  void accept(String messageId) {
    final offer = _offers[messageId];
    if (offer != null && !offer.isCompleted) offer.complete(true);
  }

  /// Phase 1 — optimised file sender.
  Future<void> _sendFile(String recipientId, Message message) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..findProxy = (_) => 'DIRECT';
    // Raise socket send buffer to 1 MB for throughput on fast Wi-Fi.
    client.idleTimeout = const Duration(seconds: 30);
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

      // 1. Offer
      final offer = await client.postUrl(base.replace(path: '/offer'));
      offer.headers.contentType = ContentType.json;
      final offerBytes = utf8.encode(
        jsonEncode({
          'sender': _deviceId,
          'id': message.id,
          'name': message.fileName,
          'size': length,
          if (message.textContent != null) 'caption': message.textContent,
          if (message.replyToId != null) 'replyToId': message.replyToId,
          if (message.replyToPreview != null)
            'replyToPreview': message.replyToPreview,
        }),
      );
      offer.contentLength = offerBytes.length;
      offer.add(offerBytes);
      final offerResp = await offer.close().timeout(const Duration(minutes: 2));
      final offerBody = await utf8.decoder.bind(offerResp).join();
      if (offerResp.statusCode != 200) {
        throw StateError(
          'The request was declined or expired. Ask the recipient to open SYNQ, then retry.',
        );
      }
      final result = jsonDecode(offerBody) as Map<String, dynamic>;
      if (result['alreadyReceived'] == true) {
        current = current.copyWith(
          status: TransferStatus.delivered,
          progress: 1,
          deliveryStatus: DeliveryStatus.delivered,
        );
        return;
      }
      final token = result['token'] as String;

      if (result['parallel'] == 1) {
        var lastPersist = 0;
        var lastBytes = 0;
        var lastElapsed = 0;
        var smoothSpeed = 0.0;
        final stats = await _sendParallel(
          client,
          base,
          token,
          file,
          length,
          message.id,
          (bytes, elapsed) {
            final period = elapsed - lastElapsed;
            final instant = period > 0
                ? max(0, bytes - lastBytes) * 1000 / period
                : 0.0;
            smoothSpeed = smoothSpeed == 0
                ? instant
                : .3 * instant + .7 * smoothSpeed;
            lastBytes = bytes;
            lastElapsed = elapsed;
            final persist = elapsed - lastPersist >= 1500;
            if (persist) lastPersist = elapsed;
            current = current.copyWith(
              progress: bytes / length,
              transferredBytes: bytes,
              totalBytes: length,
              elapsedMilliseconds: elapsed,
              averageBytesPerSec: elapsed > 0 ? bytes * 1000 / elapsed : 0,
              speedBytesPerSec: smoothSpeed,
              etaSeconds: bytes > 0
                  ? ((length - bytes) * elapsed / bytes / 1000).round()
                  : null,
            );
            ConversationStore.reportProgress(
              recipientId,
              current,
              persist: persist,
            );
          },
        );
        current = current.copyWith(
          status: TransferStatus.delivered,
          progress: 1,
          speedBytesPerSec: 0,
          averageBytesPerSec: stats > 0 ? length * 1000 / stats : 0,
          transferredBytes: length,
          totalBytes: length,
          elapsedMilliseconds: stats,
          deliveryStatus: DeliveryStatus.delivered,
        );
        return;
      }

      // Existing single-stream upload for older peers and small files.
      debugPrint(
        'SYNQ profile sender: protocol=legacy bytes=$length readBuffer=$transferBufferBytes',
      );
      final upload = await client.postUrl(
        base.replace(path: '/upload', queryParameters: {'token': token}),
      );
      upload.contentLength = length;

      var sent = 0;
      final watch = Stopwatch()..start();
      var lastUiMs = 0;
      var lastDbMs = 0;
      var speedWindow = 0; // bytes in the current speed window
      var windowStart = 0; // ms at window start
      var smoothedSpeed = 0.0;
      var minChunk = transferBufferBytes;
      var maxChunk = 0;
      debugPrint(
        'SYNQ transfer: sender read buffer $transferBufferBytes bytes',
      );

      await upload.addStream(
        TransferBuffer.read(
          file,
          length,
          bufferBytes: transferBufferBytes,
        ).map((chunk) {
          if (chunk.length < minChunk) minChunk = chunk.length;
          if (chunk.length > maxChunk) maxChunk = chunk.length;
          sent += chunk.length;
          speedWindow += chunk.length;
          final elapsed = watch.elapsedMilliseconds;
          if (elapsed - lastUiMs >= 100) {
            lastUiMs = elapsed;
            final windowMs = elapsed - windowStart;
            final speedBps = windowMs > 0 ? speedWindow * 1000 / windowMs : 0.0;
            smoothedSpeed = smoothedSpeed == 0
                ? speedBps
                : .3 * speedBps + .7 * smoothedSpeed;
            speedWindow = 0;
            windowStart = elapsed;

            final remaining = length - sent;
            final etaSec = smoothedSpeed > 0
                ? (remaining / smoothedSpeed).round()
                : null;

            final persist = elapsed - lastDbMs >= 1500;
            if (persist) lastDbMs = elapsed;

            current = current.copyWith(
              progress: length == 0 ? 0 : sent / length,
              speedBytesPerSec: smoothedSpeed,
              averageBytesPerSec: elapsed > 0 ? sent * 1000 / elapsed : 0,
              transferredBytes: sent,
              totalBytes: length,
              elapsedMilliseconds: elapsed,
              etaSeconds: etaSec,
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

      final payloadMs = watch.elapsedMilliseconds;
      final receipt = await upload.close().timeout(const Duration(minutes: 2));
      final receiptBody = await utf8.decoder.bind(receipt).join();
      if (receipt.statusCode != 200 || receiptBody != 'received') {
        throw StateError(
          'The recipient did not confirm receipt. Check the conversation and retry.',
        );
      }
      final totalMs = watch.elapsedMilliseconds;
      final avgMBs = totalMs > 0 ? (length / 1048576) / (totalMs / 1000) : 0.0;
      debugPrint(
        'SYNQ transfer: sender $length bytes, payload $payloadMs ms, receipt ${totalMs - payloadMs} ms, chunks $minChunk..$maxChunk bytes, ${avgMBs.toStringAsFixed(2)} MiB/s avg',
      );
      current = current.copyWith(
        status: TransferStatus.delivered,
        progress: 1,
        speedBytesPerSec: 0,
        averageBytesPerSec: totalMs > 0 ? length * 1000 / totalMs : 0,
        transferredBytes: sent,
        totalBytes: length,
        elapsedMilliseconds: totalMs,
        deliveryStatus: DeliveryStatus.delivered,
      );
    } catch (error) {
      debugPrint('SYNQ transfer: ${message.id} failed: $error');
      _failureReasons[message.id] = _cancelledOutgoing.remove(message.id)
          ? 'Transfer cancelled.'
          : error is StateError
          ? error.message.toString()
          : 'Connection lost or transfer failed. Check both devices and retry.';
      current = current.copyWith(
        status: TransferStatus.failed,
        deliveryStatus: DeliveryStatus.failed,
      );
    } finally {
      _clients.remove(message.id);
      _cancelledOutgoing.remove(message.id);
      client.close(force: true);
      if (source != null) await SharedStorage.close(source);
      await ConversationStore.updateMessage(recipientId, current);
    }
  }

  // ── Phase 4: Text message send ────────────────────────────────────────────

  Future<void> sendText(
    String recipientId,
    String text, {
    String? replyToId,
    String? replyToPreview,
  }) async {
    final device = ConversationStore.devices
        .where((d) => d.id == recipientId)
        .firstOrNull;
    final now = DateTime.now();
    final message = Message(
      id: _token(),
      isOutgoing: true,
      messageType: MessageType.text,
      fileName: '',
      fileSize: '',
      fileExt: '',
      time: _hhmm(now),
      timestamp: now,
      status: TransferStatus.delivered, // text messages are "instant"
      deliveryStatus: DeliveryStatus.sending,
      textContent: text,
      replyToId: replyToId,
      replyToPreview: replyToPreview,
    );
    await ConversationStore.addMessage(
      recipientId,
      message,
      name: device?.name ?? recipientId,
      initials: device?.initials,
    );
    unawaited(_sendTextMessage(recipientId, message));
  }

  Future<void> _sendTextMessage(String recipientId, Message message) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..findProxy = (_) => 'DIRECT';
    try {
      final peer = _peers[recipientId];
      if (peer == null) throw StateError('Recipient disconnected.');
      final base = Uri(
        scheme: 'http',
        host: peer.address.address,
        port: peer.port,
      );
      final req = await client.postUrl(base.replace(path: '/msg'));
      req.headers.contentType = ContentType.json;
      final body = utf8.encode(
        jsonEncode({
          'sender': _deviceId,
          'id': message.id,
          'text': message.textContent ?? '',
          if (message.replyToId != null) 'replyToId': message.replyToId,
          if (message.replyToPreview != null)
            'replyToPreview': message.replyToPreview,
        }),
      );
      req.contentLength = body.length;
      req.add(body);
      final resp = await req.close().timeout(const Duration(seconds: 10));
      await resp.drain<void>();
      if (resp.statusCode == 200) {
        final sent = message.copyWith(deliveryStatus: DeliveryStatus.delivered);
        await ConversationStore.updateMessage(recipientId, sent);
      } else {
        throw StateError('Server replied ${resp.statusCode}');
      }
    } catch (error) {
      debugPrint('SYNQ text: ${message.id} failed: $error');
      _failureReasons[message.id] = 'Could not send message. Retry.';
      await ConversationStore.updateMessage(
        recipientId,
        message.copyWith(deliveryStatus: DeliveryStatus.failed),
      );
    } finally {
      client.close(force: true);
    }
  }

  // ── Phase 5: Send delivery receipt ────────────────────────────────────────

  Future<void> _sendDeliveryReceipt(
    String recipientId,
    String messageId,
    String status,
  ) async {
    final peer = _peers[recipientId];
    if (peer == null) return;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5)
      ..findProxy = (_) => 'DIRECT';
    try {
      final base = Uri(
        scheme: 'http',
        host: peer.address.address,
        port: peer.port,
      );
      final req = await client.postUrl(base.replace(path: '/receipt'));
      req.headers.contentType = ContentType.json;
      final body = utf8.encode(
        jsonEncode({'messageId': messageId, 'status': status}),
      );
      req.contentLength = body.length;
      req.add(body);
      final resp = await req.close().timeout(const Duration(seconds: 5));
      await resp.drain<void>();
    } catch (_) {
      // Receipts are best-effort; silently swallow errors.
    } finally {
      client.close(force: true);
    }
  }

  // ── Phase 7: QR pairing token validation ──────────────────────────────────

  /// Sends a probe carrying a QR token to [address:port]; returns the peer
  /// device name if the token is accepted, null otherwise.
  Future<String?> redeemPairingToken(
    String ipAddress,
    int port,
    String token,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..findProxy = (_) => 'DIRECT';
    try {
      final base = Uri(scheme: 'http', host: ipAddress, port: port);
      final req = await client.postUrl(base.replace(path: '/pair'));
      req.headers.contentType = ContentType.json;
      final body = utf8.encode(
        jsonEncode({
          'token': token,
          'requesterId': _deviceId,
          'requesterName': UserProfile.displayName,
          'requesterPort': _server?.port,
        }),
      );
      req.contentLength = body.length;
      req.add(body);
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final respBody = await utf8.decoder.bind(resp).join();
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(respBody) as Map<String, dynamic>;
      final name = data['name'], id = data['deviceId'];
      final address = InternetAddress.tryParse(ipAddress);
      if (name is! String ||
          name.trim().isEmpty ||
          name.length > 100 ||
          id is! String ||
          id.isEmpty ||
          id.length > 128 ||
          address == null) {
        return null;
      }
      _registerPeer(id, name, address, port);
      return name;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  // ── HTTP request handler ──────────────────────────────────────────────────

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (request.method != 'POST') {
        request.response.statusCode = 405;
        return;
      }
      switch (request.uri.path) {
        case '/offer':
          await _handleOffer(request);
        case '/parallel':
          await _handleParallel(request);
        case '/upload':
          await _handleUpload(request);
        case '/msg':
          await _handleIncomingText(request);
        case '/receipt':
          await _handleReceipt(request);
        case '/pair':
          await _handlePairToken(request);
        default:
          request.response.statusCode = 404;
      }
    } catch (error) {
      debugPrint('SYNQ networking: request handler failed: $error');
      try {
        request.response.statusCode = 500;
      } catch (_) {}
    } finally {
      try {
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<void> _handleOffer(HttpRequest request) async {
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
        _offers.length + _incoming.length + _parallel.length >= 32) {
      request.response.statusCode = 409;
      return;
    }
    final sizeInt = size;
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
            existing.fileSize != _formatBytes(sizeInt))) {
      request.response.statusCode = 409;
      return;
    }
    if (existing?.status == TransferStatus.received &&
        existing?.localPath != null &&
        await SharedStorage.exists(existing!.localPath!, size: sizeInt)) {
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
    final caption = data['caption'] as String?;
    final replyToId = data['replyToId'] as String?;
    final replyToPreview = data['replyToPreview'] as String?;
    final message =
        existing?.copyWith(
          status: TransferStatus.readyToReceive,
          progress: 0,
        ) ??
        Message(
          id: id,
          isOutgoing: false,
          messageType: MessageType.file,
          fileName: safeName,
          fileSize: _formatBytes(sizeInt),
          fileExt: p.extension(safeName).replaceFirst('.', ''),
          time: _hhmm(now),
          timestamp: now,
          status: TransferStatus.readyToReceive,
          textContent: caption,
          replyToId: replyToId,
          replyToPreview: replyToPreview,
        );
    final decision = Completer<bool>();
    _offers[id] = decision;
    if (existing == null) {
      await ConversationStore.addMessage(
        sender,
        message,
        name: device.name,
        initials: device.initials,
      );
    } else {
      await ConversationStore.updateMessage(sender, message);
    }
    if (ConversationStore.isTrusted(sender) && !decision.isCompleted) {
      decision.complete(true);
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
      sizeInt,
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
    request.response.write(jsonEncode({'token': token, 'parallel': 1}));
  }

  Future<void> _handleUpload(HttpRequest request) async {
    final token = request.uri.queryParameters['token'];
    final incoming = token == null ? null : _incoming[token];
    if (incoming == null ||
        incoming.address != request.connectionInfo?.remoteAddress.address ||
        request.contentLength != incoming.size) {
      request.response.statusCode = 400;
      return;
    }
    _incoming.remove(token);
    debugPrint('SYNQ profile receiver: protocol=legacy bytes=${incoming.size}');
    _activeIncoming.add(incoming.message.id);

    final directory = Directory(
      p.join(
        (storageDirectoryOverride ?? await getApplicationDocumentsDirectory())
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
    var lastUiMs = 0;
    var lastDbMs = 0;
    var speedWindow = 0;
    var windowStart = 0;
    var smoothedSpeed = 0.0;
    var minChunk = 0;
    var maxChunk = 0;
    var current = incoming.message.copyWith(
      status: TransferStatus.sending,
      progress: 0,
    );
    await ConversationStore.updateMessage(incoming.sender, current);
    IOSink? sink;
    var published = false;
    try {
      if (storageDirectoryOverride == null && await SharedStorage.supported) {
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
          if (minChunk == 0 || chunk.length < minChunk) minChunk = chunk.length;
          if (chunk.length > maxChunk) maxChunk = chunk.length;
          if (_cancelledIncoming.remove(incoming.message.id)) {
            throw StateError('Transfer cancelled');
          }
          count += chunk.length;
          speedWindow += chunk.length;
          if (count > incoming.size) throw StateError('Unexpected file size');
          final elapsed = watch.elapsedMilliseconds;
          if (elapsed - lastUiMs >= 100) {
            lastUiMs = elapsed;
            final windowMs = elapsed - windowStart;
            final speedBps = windowMs > 0
                ? speedWindow * 1000.0 / windowMs
                : 0.0;
            smoothedSpeed = smoothedSpeed == 0
                ? speedBps
                : .3 * speedBps + .7 * smoothedSpeed;
            speedWindow = 0;
            windowStart = elapsed;
            final remaining = incoming.size - count;
            final etaSec = smoothedSpeed > 0
                ? (remaining / smoothedSpeed).round()
                : null;
            final persist = elapsed - lastDbMs >= 1500;
            if (persist) lastDbMs = elapsed;
            current = current.copyWith(
              progress: incoming.size == 0 ? 0 : count / incoming.size,
              speedBytesPerSec: smoothedSpeed,
              averageBytesPerSec: elapsed > 0 ? count * 1000 / elapsed : 0,
              transferredBytes: count,
              totalBytes: incoming.size,
              elapsedMilliseconds: elapsed,
              etaSeconds: etaSec,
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

      final payloadMs = watch.elapsedMilliseconds;
      await sink.flush();
      await sink.close();
      if (_cancelledIncoming.remove(incoming.message.id)) {
        throw StateError('Transfer cancelled');
      }
      if (count != incoming.size) throw StateError('Incomplete file');

      String localPath;
      if (shared != null) {
        await SharedStorage.publish(shared);
        published = true;
        localPath = shared.uri!;
      } else {
        await temporary!.rename(destination!.path);
        localPath = destination.path;
      }

      final done = current.copyWith(
        status: TransferStatus.received,
        progress: 1,
        localPath: localPath,
        speedBytesPerSec: 0,
        averageBytesPerSec: watch.elapsedMilliseconds > 0
            ? count * 1000 / watch.elapsedMilliseconds
            : 0,
        transferredBytes: count,
        totalBytes: incoming.size,
        elapsedMilliseconds: watch.elapsedMilliseconds,
        deliveryStatus: DeliveryStatus.delivered,
      );
      await ConversationStore.updateMessage(incoming.sender, done);
      request.response.write('received');
      debugPrint(
        'SYNQ transfer: receiver $count bytes, payload and storage $payloadMs ms, finalization ${watch.elapsedMilliseconds - payloadMs} ms, network chunks $minChunk..$maxChunk bytes',
      );

      // Phase 5: tell sender their message was delivered.
      unawaited(
        _sendDeliveryReceipt(incoming.sender, incoming.message.id, 'delivered'),
      );
    } catch (error) {
      debugPrint('SYNQ transfer: upload failed: $error');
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
      _failureReasons[incoming.message.id] = 'Could not save the file. Check storage and permissions, then ask the sender to retry.';
      await ConversationStore.updateMessage(
        incoming.sender,
        current.copyWith(status: TransferStatus.failed),
      );
      request.response.statusCode = 500;
    } finally {
      _activeIncoming.remove(incoming.message.id);
      _cancelledIncoming.remove(incoming.message.id);
    }
  }

  // ── Phase 4: incoming text message ────────────────────────────────────────

  Future<void> _handleIncomingText(HttpRequest request) async {
    if (request.contentLength < 0 || request.contentLength > 8192) {
      request.response.statusCode = 400;
      return;
    }
    final data = jsonDecode(
      await utf8.decoder.bind(request).join(),
    ) as Map<String, dynamic>;
    final sender = data['sender'];
    final id = data['id'];
    final text = data['text'];
    if (sender is! String ||
        id is! String ||
        text is! String ||
        text.isEmpty ||
        text.length > 4096 ||
        _peers[sender]?.address.address !=
            request.connectionInfo?.remoteAddress.address) {
      request.response.statusCode = 400;
      return;
    }
    final device = ConversationStore.devices
        .where((d) => d.id == sender)
        .firstOrNull;
    if (device == null) {
      request.response.statusCode = 403;
      return;
    }
    // Deduplicate.
    if (ConversationStore.messagesFor(sender).any((m) => m.id == id)) {
      request.response.statusCode = 200;
      return;
    }
    final now = DateTime.now();
    final message = Message(
      id: id,
      isOutgoing: false,
      messageType: MessageType.text,
      fileName: '',
      fileSize: '',
      fileExt: '',
      time: _hhmm(now),
      timestamp: now,
      status: TransferStatus.delivered,
      deliveryStatus: DeliveryStatus.delivered,
      textContent: text,
      replyToId: data['replyToId'] as String?,
      replyToPreview: data['replyToPreview'] as String?,
    );
    await ConversationStore.addMessage(
      sender,
      message,
      name: device.name,
      initials: device.initials,
    );
    // Acknowledge.
    unawaited(_sendDeliveryReceipt(sender, id, 'delivered'));
    request.response.statusCode = 200;
  }

  // ── Phase 5: incoming delivery receipt ────────────────────────────────────

  Future<void> _handleReceipt(HttpRequest request) async {
    if (request.contentLength < 0 || request.contentLength > 512) {
      request.response.statusCode = 400;
      return;
    }
    final data = jsonDecode(
      await utf8.decoder.bind(request).join(),
    ) as Map<String, dynamic>;
    final messageId = data['messageId'];
    final status = data['status'];
    if (messageId is! String || status is! String) {
      request.response.statusCode = 400;
      return;
    }
    final remoteAddr = request.connectionInfo?.remoteAddress.address;
    final senderId = _peers.entries
        .where((e) => e.value.address.address == remoteAddr)
        .map((e) => e.key)
        .firstOrNull;
    if (senderId == null) {
      request.response.statusCode = 403;
      return;
    }
    final deliveryStatus = switch (status) {
      'sent' => DeliveryStatus.sent,
      'delivered' => DeliveryStatus.delivered,
      'read' => DeliveryStatus.read,
      _ => null,
    };
    if (deliveryStatus == null) {
      request.response.statusCode = 400;
      return;
    }
    // Find message in any outgoing conversation and update status.
    for (final msgs in ConversationStore.allMessages) {
      final idx = msgs.value.indexWhere(
        (m) => m.id == messageId && m.isOutgoing,
      );
      if (idx >= 0) {
        final updated = msgs.value[idx].copyWith(
          deliveryStatus: deliveryStatus,
        );
        await ConversationStore.updateMessage(msgs.key, updated);
        break;
      }
    }
    request.response.statusCode = 200;
  }

  // ── Phase 7: incoming pair token ──────────────────────────────────────────

  Future<void> _handlePairToken(HttpRequest request) async {
    if (request.contentLength < 0 || request.contentLength > 1024) {
      request.response.statusCode = 400;
      return;
    }
    final data = jsonDecode(
      await utf8.decoder.bind(request).join(),
    ) as Map<String, dynamic>;
    final token = data['token'];
    final requesterId = data['requesterId'];
    final requesterName = data['requesterName'];
    final requesterPort = data['requesterPort'];
    if (token is! String ||
        requesterId is! String ||
        requesterName is! String) {
      request.response.statusCode = 400;
      return;
    }
    final db = DatabaseService.instance;
    if (db == null) {
      request.response.statusCode = 503;
      return;
    }
    final row = await db.consumePairingToken(token);
    if (row == null) {
      request.response.statusCode = 403; // invalid or expired token
      return;
    }
    // Register requester as a known device.
    await db.saveDevice(
      id: requesterId,
      name: requesterName,
      initials: requesterName.isNotEmpty ? requesterName[0].toUpperCase() : '?',
      deviceType: 'SYNQ device',
    );
    final remote = request.connectionInfo?.remoteAddress;
    if (remote != null &&
        requesterPort is int &&
        requesterPort > 0 &&
        requesterPort <= 65535 &&
        requesterName.trim().isNotEmpty &&
        requesterName.length <= 100 &&
        requesterId.isNotEmpty &&
        requesterId.length <= 128) {
      _registerPeer(requesterId, requesterName, remote, requesterPort);
    }
    request.response.headers.contentType = ContentType.json;
    request.response.write(
      jsonEncode({'name': UserProfile.displayName, 'deviceId': _deviceId}),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1073741824) {
      return '${(bytes / 1048576).toStringAsFixed(2)} MB';
    }
    return '${(bytes / 1073741824).toStringAsFixed(2)} GB';
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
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
