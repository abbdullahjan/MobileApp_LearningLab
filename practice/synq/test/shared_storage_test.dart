import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:synq/core/store/shared_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('synq/storage');
  final calls = <MethodCall>[];
  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'supported':
              return true;
            case 'create':
              return {
                'uri': 'content://media/1',
                'path': '/tmp/synq-pending',
                'handle': 'h1',
              };
            case 'openRead':
              return {'path': '/tmp/synq-source', 'handle': 'h2', 'size': 123};
            default:
              return null;
          }
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );
  test('pending entry is published and references content URI', () async {
    expect(await SharedStorage.supported, isTrue);
    final handle = await SharedStorage.create('picture.jpg');
    expect(handle.uri, 'content://media/1');
    await SharedStorage.publish(handle);
    expect(calls.last.method, 'publish');
    expect(calls.last.arguments, {'uri': 'content://media/1', 'handle': 'h1'});
  });
  test(
    'content URI forwards through a readable handle and closes it',
    () async {
      final source = await SharedStorage.openRead('content://media/1');
      expect(source.size, 123);
      expect(source.path, '/tmp/synq-source');
      await SharedStorage.close(source);
      expect(calls.map((c) => c.method), ['openRead', 'close']);
    },
  );
  test('normal path remains readable and missing file is reported', () async {
    final directory = await Directory.systemTemp.createTemp('synq_storage_');
    final file = File('${directory.path}/file.txt');
    await file.writeAsString('hello');
    expect(await SharedStorage.exists(file.path, size: 5), isTrue);
    expect(await SharedStorage.exists(file.path, size: 4), isFalse);
    await file.delete();
    expect(await SharedStorage.exists(file.path), isFalse);
    await directory.delete();
  });
}
