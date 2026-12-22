part of 'lan_service.dart';

class _DigestResult implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest digest) => value = digest;

  @override
  void close() {}
}

class _ParallelIncoming {
  _ParallelIncoming(this.incoming, this.directory, this.file, this.count, this.output);
  final _Incoming incoming;
  final Directory directory;
  final File file;
  final int count;
  final RandomAccessFile output;
  Future<void> writes = Future.value();
  bool closed = false;
  bool finalizing = false;
  int lastUiMs = 0;
  int lastDbMs = 0;
  int chunks = 0;
  int minChunk = 0;
  int maxChunk = 0;
  int peakActive = 0;
  int? firstByteMs;
  int? payloadCompleteMs;
  int sampledWriteWaitUs = 0;
  int sampledWrites = 0;
  Future<void> writeAt(int offset, List<int> data) {
    final next = writes.then((_) async {
      await output.setPosition(offset);
      await output.writeFrom(data);
    });
    writes = next.catchError((Object _) {});
    return next;
  }
  Future<void> close() async {
    if (closed) return;
    closed = true;
    try { await writes; } finally { await output.close(); }
  }
  final Set<int> active = {};
  final Set<int> completed = {};
  final Map<int, int> progress = {};
  final Stopwatch watch = Stopwatch()..start();
  Timer? timeout;
}

extension _ParallelTransfer on LanService {
  Future<void> _cleanupParallelFiles() async {
    try {
      final parent = storageDirectoryOverride ?? await getTemporaryDirectory();
      await for (final entry in parent.list(followLinks: false)) {
        if (entry is Directory && p.basename(entry.path).startsWith('synq-parallel-')) {
          try { await entry.delete(recursive: true); } catch (_) {}
        }
      }
    } catch (_) {}
  }
  (int, int) _range(int size, int count, int index) {
    final start = size * index ~/ count;
    return (start, size * (index + 1) ~/ count - start);
  }

  Future<int> _sendParallel(HttpClient client, Uri base, String token, File file,
      int length, String messageId, void Function(int, int) progress) async {
    final watch = Stopwatch()..start();
    final count = length < 32 * 1024 * 1024 ? 1 : (_clients.length > 1 ? 2 : 4);
    debugPrint('SYNQ profile sender: protocol=parallel ranges=$count bytes=$length readBuffer=$transferBufferBytes');
    Future<String> call(String action, [Map<String, String> extra = const {}]) async {
      final request = await client.postUrl(base.replace(path: '/parallel', queryParameters: {'token': token, 'action': action, ...extra}));
      request.contentLength = 0;
      final response = await request.close().timeout(const Duration(minutes: 2));
      final body = await utf8.decoder.bind(response).join();
      if (response.statusCode != 200) throw StateError('Parallel transfer failed. Please retry.');
      return body;
    }
    try {
      await call('init', {'count': '$count'});
      final sent = List<int>.filled(count, 0);
      var lastUpdate = 0;
      Digest? streamedHash;
      await Future.wait(List.generate(count, (index) async {
        final (start, size) = _range(length, count, index);
        for (var attempt = 0; attempt < 2; attempt++) {
          sent[index] = 0;
          final digest = count == 1 ? _DigestResult() : null;
          final hashSink = digest == null ? null : sha256.startChunkedConversion(digest);
          final request = await client.postUrl(base.replace(path: '/parallel', queryParameters: {'token': token, 'action': 'range', 'index': '$index'}));
          request.contentLength = size;
          await request.addStream(TransferBuffer.read(file, size, start: start, bufferBytes: transferBufferBytes).map((chunk) {
          hashSink?.add(chunk);
            sent[index] += chunk.length;
            if (watch.elapsedMilliseconds - lastUpdate >= 100) {
              lastUpdate = watch.elapsedMilliseconds;
              progress(sent.fold<int>(0, (a, b) => a + b), lastUpdate);
            }
            return chunk;
          }));
        hashSink?.close();
          final response = await request.close().timeout(const Duration(minutes: 2));
          await response.drain<void>();
        if (response.statusCode == 200) {
          streamedHash = digest?.value;
          return;
        }
          if (response.statusCode != 500 || attempt == 1) throw StateError('A file segment failed. Please retry.');
        }
      }));
      final payloadMs = watch.elapsedMilliseconds;
      if (_cancelledOutgoing.contains(messageId)) throw StateError('Cancelled');
      final hash = streamedHash ?? await sha256.bind(file.openRead().map((chunk) {
        if (_cancelledOutgoing.contains(messageId)) throw StateError('Cancelled');
        return chunk;
      })).first;
      final hashMs = watch.elapsedMilliseconds - payloadMs;
      final receipt = await call('finish', {'sha256': hash.toString()});
      if (receipt != 'received') throw StateError('The recipient did not confirm receipt.');
      debugPrint('SYNQ profile sender: bytes=$length ranges=$count payloadMs=$payloadMs hashMs=$hashMs finishRoundTripMs=${watch.elapsedMilliseconds - payloadMs - hashMs} totalMs=${watch.elapsedMilliseconds}');
      return watch.elapsedMilliseconds;
    } catch (_) {
      // The original client may have been closed by cancellation.
      final abort = HttpClient()..connectionTimeout = const Duration(seconds: 2);
      try {
        final request = await abort.postUrl(base.replace(path: '/parallel', queryParameters: {'token': token, 'action': 'abort'}));
        request.contentLength = 0;
        await (await request.close().timeout(const Duration(seconds: 3))).drain<void>();
      } catch (_) {} finally { abort.close(force: true); }
      rethrow;
    }
  }

  Future<void> _disposeParallel(String token, _ParallelIncoming session, {bool failed = true}) async {
    if (!identical(_parallel[token], session)) return;
    _parallel.remove(token);
    session.timeout?.cancel();
    _activeIncoming.remove(session.incoming.message.id);
    _cancelledIncoming.remove(session.incoming.message.id);
    if (failed) {
      await ConversationStore.updateMessage(session.incoming.sender, session.incoming.message.copyWith(status: TransferStatus.failed));
    }
    try { await session.close(); } catch (_) {}
    try { await session.directory.delete(recursive: true); } catch (_) {}
  }

  Future<void> _handleParallel(HttpRequest request) async {
    final token = request.uri.queryParameters['token'];
    final action = request.uri.queryParameters['action'];
    if (token == null) { request.response.statusCode = 400; return; }
    final remote = request.connectionInfo?.remoteAddress.address;
    if (action == 'init') {
      final incoming = _incoming[token];
      final count = int.tryParse(request.uri.queryParameters['count'] ?? '');
      if (incoming == null || incoming.address != remote || ![1, 2, 4, 8].contains(count) || request.contentLength != 0) {
        request.response.statusCode = 400; return;
      }
      _incoming.remove(token);
      final parent = storageDirectoryOverride ?? await getTemporaryDirectory();
      final directory = await parent.createTemp('synq-parallel-');
      final file = File(p.join(directory.path, 'incoming.part'));
      final output = await file.open(mode: FileMode.write);
      await output.truncate(incoming.size);
      final session = _ParallelIncoming(incoming, directory, file, count!, output);
      debugPrint('SYNQ profile receiver: protocol=parallel ranges=$count bytes=${incoming.size}');
      _parallel[token] = session;
      _activeIncoming.add(incoming.message.id);
      session.timeout = Timer(const Duration(minutes: 30), () => unawaited(_disposeParallel(token, session)));
      await ConversationStore.updateMessage(incoming.sender, incoming.message.copyWith(status: TransferStatus.sending));
      return;
    }
    final session = _parallel[token];
    if (session == null || session.incoming.address != remote) { request.response.statusCode = 400; return; }
    final incoming = session.incoming;
    if (action == 'abort') {
      _cancelledIncoming.add(incoming.message.id);
      if (session.finalizing) unawaited(SharedStorage.cancelCopy(incoming.message.id));
      if (session.active.isEmpty && !session.finalizing) await _disposeParallel(token, session);
      return;
    }
    if (action == 'range') {
      final index = int.tryParse(request.uri.queryParameters['index'] ?? '');
      if (index == null || index < 0 || index >= session.count || session.active.contains(index) || session.completed.contains(index)) {
        request.response.statusCode = 409; return;
      }
      final (start, size) = _range(incoming.size, session.count, index);
      if (request.contentLength != size) { request.response.statusCode = 400; return; }
      session.active.add(index);
      session.peakActive = max(session.peakActive, session.active.length);
      var written = 0;
      try {
        await for (final chunk in request) {
          if (_cancelledIncoming.contains(incoming.message.id)) throw StateError('Cancelled');
          written += chunk.length;
          if (written > size) throw StateError('Invalid range');
          session.firstByteMs ??= session.watch.elapsedMilliseconds;
          session.chunks++;
          if (session.minChunk == 0 || chunk.length < session.minChunk) session.minChunk = chunk.length;
          if (chunk.length > session.maxChunk) session.maxChunk = chunk.length;
          final sample = session.chunks % 64 == 0 ? (Stopwatch()..start()) : null;
          await session.writeAt(start + written - chunk.length, chunk);
          if (sample != null) {
            session.sampledWriteWaitUs += sample.elapsedMicroseconds;
            session.sampledWrites++;
          }
          session.progress[index] = written;
          final total = session.progress.values.fold<int>(0, (a, b) => a + b);
          final elapsed = session.watch.elapsedMilliseconds;
          if (elapsed - session.lastUiMs >= 100) {
          session.lastUiMs = elapsed;
          final persist = elapsed - session.lastDbMs >= 1500;
          if (persist) session.lastDbMs = elapsed;
          ConversationStore.reportProgress(incoming.sender, incoming.message.copyWith(status: TransferStatus.sending,
            progress: total / incoming.size, transferredBytes: total, totalBytes: incoming.size,
            elapsedMilliseconds: elapsed, speedBytesPerSec: elapsed > 0 ? total * 1000 / elapsed : 0), persist: persist);
          }
        }
        if (written != size) throw StateError('Incomplete range');
        session.completed.add(index);
        if (session.completed.length == session.count) {
          session.payloadCompleteMs = session.watch.elapsedMilliseconds;
        }
      } catch (_) {
        session.progress.remove(index);
        request.response.statusCode = 500;
      } finally {
        session.active.remove(index);
        if (_cancelledIncoming.contains(incoming.message.id) && session.active.isEmpty) await _disposeParallel(token, session);
      }
      return;
    }
    if (action != 'finish' || session.finalizing || session.completed.length != session.count || session.active.isNotEmpty) {
      request.response.statusCode = 409; return;
    }
    session.finalizing = true;
    session.timeout?.cancel();
    final finishRequestMs = session.watch.elapsedMilliseconds;
    final profile = Stopwatch()..start();
    var verifyAndCopyMs = 0;
    var publicationMs = 0;
    StorageHandle? shared;
    try {
      await session.close();
      if (_cancelledIncoming.contains(incoming.message.id)) throw StateError('Cancelled');
      final expected = request.uri.queryParameters['sha256'];
      if (expected == null || !RegExp(r'^[a-f0-9]{64}$').hasMatch(expected)) {
        throw StateError('File integrity check failed');
      }
      String path;
      if (storageDirectoryOverride == null && await SharedStorage.supported) {
        shared = await SharedStorage.create(incoming.message.fileName);
        final actual = await SharedStorage.copyAndHash(session.file.path, shared.path, incoming.message.id);
        if (actual != expected) throw StateError('File integrity check failed');
        verifyAndCopyMs = profile.elapsedMilliseconds;
        if (_cancelledIncoming.contains(incoming.message.id)) throw StateError('Cancelled');
        await SharedStorage.publish(shared);
        publicationMs = profile.elapsedMilliseconds - verifyAndCopyMs;
        path = shared.uri!;
        shared = null;
      } else {
        final actual = await sha256.bind(session.file.openRead().map((chunk) {
          if (_cancelledIncoming.contains(incoming.message.id)) throw StateError('Cancelled');
          return chunk;
        })).first;
        if (actual.toString() != expected) throw StateError('File integrity check failed');
        verifyAndCopyMs = profile.elapsedMilliseconds;
        final target = Directory(p.join((storageDirectoryOverride ?? await getApplicationDocumentsDirectory()).path, 'received', _token()));
        await target.create(recursive: true);
        path = p.join(target.path, incoming.message.fileName);
        await session.file.rename(path);
      }
      final totalMs = session.watch.elapsedMilliseconds;
      await ConversationStore.updateMessage(incoming.sender, incoming.message.copyWith(status: TransferStatus.received, progress: 1, localPath: path,
        transferredBytes: incoming.size, totalBytes: incoming.size, elapsedMilliseconds: totalMs,
        averageBytesPerSec: totalMs > 0 ? incoming.size * 1000 / totalMs : 0,
        deliveryStatus: DeliveryStatus.delivered));
      request.response.write('received');
      debugPrint('SYNQ profile receiver: bytes=${incoming.size} ranges=${session.count} peakActive=${session.peakActive} chunks=${session.chunks} chunkMin=${session.minChunk} chunkMax=${session.maxChunk} firstByteMs=${session.firstByteMs} payloadCompleteMs=${session.payloadCompleteMs} finishRequestMs=$finishRequestMs verifyAndCopyMs=$verifyAndCopyMs publicationMs=$publicationMs finishHandlerMs=${profile.elapsedMilliseconds} sampledWrites=${session.sampledWrites} sampledWriteWaitUs=${session.sampledWriteWaitUs}');
      unawaited(_sendDeliveryReceipt(incoming.sender, incoming.message.id, 'delivered'));
      await _disposeParallel(token, session, failed: false);
    } catch (error) {
      debugPrint('SYNQ parallel transfer failed: $error');
      if (shared != null) { try { await SharedStorage.discard(shared); } catch (_) {} }
      await _disposeParallel(token, session);
      request.response.statusCode = 500;
    }
  }
}







