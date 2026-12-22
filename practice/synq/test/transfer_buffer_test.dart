import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:synq/core/network/transfer_buffer.dart';
import 'package:synq/features/qr/pairing_qr.dart';

void main() {
  test('validates SYNQ pairing QR and rejects invalid data', () {
    final token = 'a' * 64;
    final qr = PairingQr.parse('{"app":"synq1","ip":"192.168.1.2","port":1234,"token":"$token"}');
    expect(qr.ip, '192.168.1.2');
    for (final value in ['not json', '{}', '{"app":"synq1","ip":"127.0.0.1","port":1,"token":"$token"}', '{"app":"synq1","ip":"192.168.1.2","port":99999,"token":"$token"}']) {
      expect(() => PairingQr.parse(value), throwsFormatException);
    }
  });
  for (final size in [64, 256, 512, 1024, 2048, 4096, 8192]) {
    test('bounded ${size}KiB reads preserve bytes', () async {
      final dir = await Directory.systemTemp.createTemp('synq_buffer_');
      final file = File('${dir.path}/file.bin');
      final data = List<int>.generate(3 * 1024 * 1024 + 73, (i) => i % 251);
      await file.writeAsBytes(data);
      final result = <int>[];
      await for (final chunk in TransferBuffer.read(file, data.length, bufferBytes: size * 1024)) {
        expect(chunk.length, lessThanOrEqualTo(size * 1024));
        result.addAll(chunk);
      }
      expect(sha256.convert(result), sha256.convert(data));
      await dir.delete(recursive: true);
    });
  }
  test('cancelled stream closes file and permits subsequent reads', () async {
    final dir = await Directory.systemTemp.createTemp('synq_cancel_buffer_');
    final file = File('${dir.path}/file.bin');
    await file.writeAsBytes(List.filled(1024 * 1024, 4));
    await TransferBuffer.read(file, 1024 * 1024, bufferBytes: 65536).first;
    expect(await TransferBuffer.read(file, 1024 * 1024).length, 1);
    await dir.delete(recursive: true);
  });
}
