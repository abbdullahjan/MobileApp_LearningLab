import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/network/lan_service.dart';
import 'pairing_qr.dart';

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});
  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> with WidgetsBindingObserver {
  static const _camera = MethodChannel('synq/camera');
  final _controller = MobileScannerController(autoStart: false, detectionSpeed: DetectionSpeed.noDuplicates, formats: [BarcodeFormat.qrCode]);
  bool _processing = false;
  bool _starting = false;
  bool _completed = false;
  String _permission = 'loading';
  String? _message;
  bool _success = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _startCamera(request: true));
  }

  Future<void> _startCamera({bool request = false}) async {
    if (_starting || _completed || !mounted) return;
    _starting = true;
    try {
      var status = await _camera.invokeMethod<String>('status') ?? 'denied';
      if (status == 'denied' && request) status = await _camera.invokeMethod<String>('request') ?? 'denied';
      if (!mounted) return;
      setState(() => _permission = status);
      if (status == 'granted' && !_controller.value.isRunning) await _controller.start();
    } catch (_) {
      if (mounted) setState(() { _permission = 'error'; _message = 'Could not start the camera. Close other camera apps and retry.'; });
    } finally { _starting = false; }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_startCamera());
    } else if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (!_starting) unawaited(_controller.stop());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.dispose());
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_processing || _completed) return;
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    setState(() { _processing = true; _message = null; });
    try {
      final qr = PairingQr.parse(raw);
      setState(() { _message = 'Connecting to ${qr.ip}…'; _success = true; });
      final name = await LanService.instance.redeemPairingToken(qr.ip, qr.port, qr.token);
      if (!mounted) return;
      if (name == null) {
        setState(() { _message = 'Could not connect. The code may be expired or already used; generate a new code and check both devices are on the same network.'; _success = false; });
        return;
      }
      _completed = true;
      setState(() { _message = 'Connected to $name.'; _success = true; });
      await _controller.stop();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (mounted) Navigator.of(context).pop(true);
    } on FormatException catch (error) {
      if (mounted) setState(() { _message = error.message; _success = false; });
    } catch (_) {
      if (mounted) setState(() { _message = 'Could not read this code. Try again.'; _success = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        if (_permission == 'granted') MobileScanner(controller: _controller, onDetect: _onDetect,
          placeholderBuilder: (_, _) => const Center(child: CircularProgressIndicator()),
          errorBuilder: (_, error, _) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Text('Camera unavailable. Close other camera apps and retry.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white)), TextButton(onPressed: () => _startCamera(), child: const Text('Retry camera'))])))),
        SafeArea(child: Column(children: [
          Row(children: [
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: Colors.white), tooltip: 'Close scanner'),
            const Expanded(child: Text('Scan SYNQ QR code', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold))),
            ValueListenableBuilder(valueListenable: _controller, builder: (_, state, _) => IconButton(onPressed: state.isRunning && state.torchState != TorchState.unavailable ? () => _controller.toggleTorch() : null, icon: Icon(state.torchState == TorchState.on ? Icons.flash_on : Icons.flash_off, color: Colors.white), tooltip: 'Toggle flashlight')),
            ValueListenableBuilder(valueListenable: _controller, builder: (_, state, _) => IconButton(onPressed: state.isRunning && (state.availableCameras ?? 0) > 1 ? () => _controller.switchCamera() : null, icon: const Icon(Icons.cameraswitch, color: Colors.white), tooltip: 'Switch camera')),
          ]),
          const Spacer(),
          if (_permission == 'granted') ...[
            Container(width: 240, height: 240, decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 2), borderRadius: BorderRadius.circular(16))),
            const SizedBox(height: 20),
            const Text('Point at the other device’s QR code', style: TextStyle(color: Colors.white)),
          ] else if (_permission != 'loading') ...[
            Padding(padding: const EdgeInsets.all(24), child: Text(_permission == 'permanentlyDenied' ? 'Camera permission is disabled. Enable it in app settings to scan a QR code.' : 'Camera access is needed to scan a QR code.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white))),
            FilledButton(onPressed: _permission == 'permanentlyDenied' ? () => _camera.invokeMethod<void>('settings') : () => _startCamera(request: true), child: Text(_permission == 'permanentlyDenied' ? 'Open app settings' : 'Allow camera')),
          ],
          const Spacer(),
          if (_message != null) Padding(padding: const EdgeInsets.all(20), child: Material(color: _success ? scheme.primaryContainer : scheme.errorContainer, borderRadius: BorderRadius.circular(14), child: Padding(padding: const EdgeInsets.all(14), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_message!, style: TextStyle(color: _success ? scheme.onPrimaryContainer : scheme.onErrorContainer)), if (!_success) TextButton(onPressed: () => setState(() { _processing = false; _message = null; }), child: const Text('Scan again'))])))) else const SizedBox(height: 70),
        ])),
      ]),
    );
  }
}
