import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:synq/features/qr/qr_scan_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('synq/camera');
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  testWidgets('denied camera permission shows a retry', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => call.method == 'status' || call.method == 'request' ? 'denied' : null);
    await tester.pumpWidget(const MaterialApp(home: QrScanScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Allow camera'), findsOneWidget);
  });
  testWidgets('permanently denied camera permission offers settings', (tester) async {
    var opened = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'settings') { opened = true; return null; }
      return 'permanentlyDenied';
    });
    await tester.pumpWidget(const MaterialApp(home: QrScanScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open app settings'));
    expect(opened, isTrue);
  });
}
