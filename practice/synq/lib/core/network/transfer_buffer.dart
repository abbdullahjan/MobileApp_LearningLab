import 'dart:async';
import 'dart:collection';
import 'dart:io';

/// Limits simultaneous allocated file-read blocks across all transfers.
class TransferBuffer {
  static const int defaultBytes = 2 * 1024 * 1024;
  static const int maxConcurrentReads = 4;
  static int _active = 0;
  static final Queue<Completer<void>> _waiting = Queue();

  static Future<void> _acquire() {
    if (_active < maxConcurrentReads) { _active++; return Future.value(); }
    final next = Completer<void>();
    _waiting.add(next);
    return next.future;
  }
  static void _release() {
    if (_waiting.isNotEmpty) { _waiting.removeFirst().complete(); } else { _active--; }
  }

  /// Each permit remains held until the consumer requests the next block.
  static Stream<List<int>> read(File file, int length, {int bufferBytes = defaultBytes, int start = 0}) async* {
    if (bufferBytes <= 0 || bufferBytes > 8 * 1024 * 1024) throw ArgumentError.value(bufferBytes, 'bufferBytes');
    final input = await file.open();
    if (start != 0) await input.setPosition(start);
    var remaining = length;
    try {
      while (remaining > 0) {
        await _acquire();
        try {
          final block = await input.read(remaining < bufferBytes ? remaining : bufferBytes);
          if (block.isEmpty) throw const FileSystemException('File ended before the expected size');
          remaining -= block.length;
          yield block;
        } finally { _release(); }
      }
    } finally { await input.close(); }
  }
}


