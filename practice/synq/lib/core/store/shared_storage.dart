import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class StorageHandle {
  const StorageHandle({required this.path, this.uri, this.handle, this.size});
  final String path;
  final String? uri;
  final String? handle;
  final int? size;
}

class SharedStorage {
  static const _channel = MethodChannel('synq/storage');
  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool isContent(String path) => path.startsWith('content://');

  static Future<bool> get supported async =>
      _android && (await _channel.invokeMethod<bool>('supported') ?? false);
  static Future<void> cleanup() async {
    if (_android) await _channel.invokeMethod<void>('cleanup');
  }

  static Future<StorageHandle> create(String name) async {
    final data = (await _channel.invokeMapMethod<String, dynamic>('create', {
      'name': name,
    }))!;
    return StorageHandle(
      path: data['path'] as String,
      uri: data['uri'] as String,
      handle: data['handle'] as String,
    );
  }

  static Future<StorageHandle> openRead(String path) async {
    if (!isContent(path)) {
      return StorageHandle(path: path, size: await File(path).length());
    }
    final data = (await _channel.invokeMapMethod<String, dynamic>('openRead', {
      'uri': path,
    }))!;
    final filePath = data['path'] as String;
    final reportedSize = data['size'] as int;
    return StorageHandle(
      path: filePath,
      handle: data['handle'] as String,
      size: reportedSize >= 0 ? reportedSize : await File(filePath).length(),
    );
  }

  static Future<bool> exists(String path, {int? size}) async {
    StorageHandle? opened;
    try {
      opened = await openRead(path);
      return size == null || opened.size == size;
    } catch (_) {
      return false;
    } finally {
      if (opened != null) await close(opened);
    }
  }

  static Future<void> close(StorageHandle handle) async {
    if (handle.handle != null) {
      await _channel.invokeMethod<void>('close', {'handle': handle.handle});
    }
  }

  static Future<void> publish(StorageHandle handle) async =>
      _channel.invokeMethod<void>('publish', {
        'uri': handle.uri,
        'handle': handle.handle,
      });
  static Future<void> discard(StorageHandle handle) async =>
      _channel.invokeMethod<void>('delete', {
        'uri': handle.uri,
        'handle': handle.handle,
      });
  static Future<String> copyAndHash(String source, String destination, String id) async =>
      (await _channel.invokeMethod<String>('copyAndHash', {
        'source': source, 'destination': destination, 'id': id,
      }))!;
  static Future<void> cancelCopy(String id) async {
    if (_android) await _channel.invokeMethod<void>('cancelCopy', {'id': id});
  }
  static Future<void> view(String uri) async =>
      _channel.invokeMethod<void>('view', {'uri': uri});
  static Future<void> share(String uri) async =>
      _channel.invokeMethod<void>('share', {'uri': uri});
}
