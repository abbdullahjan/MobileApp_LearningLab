import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/network/lan_service.dart';
import 'pairing_qr.dart';

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});
  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> with WidgetsBindingObserver {
  static const _camera = MethodChannel('synq/camera');
  String _permission = 'loading';
  String? _message;
  bool _busy = false;
  bool _returnedFromSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start(request: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _returnedFromSettings) {
      _returnedFromSettings = false;
      _start();
    }
  }

  Future<void> _start({bool request = false}) async {
    if (_busy || !mounted) return;
    _busy = true;
    try {
      var permission = await _camera.invokeMethod<String>('status') ?? 'denied';
      if (permission == 'denied' && request) {
        permission = await _camera.invokeMethod<String>('request') ?? 'denied';
      }
      if (!mounted) return;
      setState(() { _permission = permission; _message = null; });
      if (permission != 'granted') return;
      final raw = await _camera.invokeMethod<String>('scan');
      if (!mounted) return;
      if (raw == null) { Navigator.of(context).pop(); return; }
      final qr = PairingQr.parse(raw);
      setState(() => _message = 'Connecting to ${qr.ip}…');
      final name = await LanService.instance.redeemPairingToken(qr.ip, qr.port, qr.token);
      if (!mounted) return;
      if (name == null) {
        setState(() => _message = 'Could not connect. The code may have expired. Generate another code and check both devices are on the same network.');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Connected to $name.')));
        Navigator.of(context).pop(true);
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() { _permission = 'error'; _message = 'Could not open the camera. Close other camera apps and try again.'; });
    } finally { _busy = false; }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan SYNQ QR code')),
      body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_permission == 'loading') const CircularProgressIndicator()
        else if (_permission == 'denied' || _permission == 'permanentlyDenied') ...[
          Text(_permission == 'permanentlyDenied' ? 'Camera permission is disabled. Enable it in app settings to scan a QR code.' : 'Camera access is needed to scan a QR code.', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: _permission == 'permanentlyDenied' ? () { _returnedFromSettings = true; _camera.invokeMethod<void>('settings'); } : () => _start(request: true), child: Text(_permission == 'permanentlyDenied' ? 'Open app settings' : 'Allow camera')),
        ] else if (_message != null) ...[
          Text(_message!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => _start(), child: const Text('Scan again')),
        ] else const CircularProgressIndicator(),
      ]))),
    );
  }
}
