import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/network/lan_service.dart';

/// Scans a SYNQ QR code from another device and initiates pairing.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    returnImage: false,
  );

  bool _processing = false;
  String? _resultMessage;
  bool _success = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_processing) return;
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;

    setState(() { _processing = true; _resultMessage = null; });

    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['app'] != 'synq1') {
        _showResult('Not a SYNQ QR code.', success: false);
        return;
      }
      final ip = data['ip'] as String?;
      final port = data['port'];
      final token = data['token'] as String?;
      if (ip == null || port is! int || token == null) {
        _showResult('Invalid QR code format.', success: false);
        return;
      }

      _showResult('Connecting to $ip…', success: true);

      final peerName =
          await LanService.instance.redeemPairingToken(ip, port, token);

      if (peerName == null) {
        _showResult(
          'Pairing failed. The code may be expired or already used.',
          success: false,
        );
        return;
      }

      _showResult('Paired with $peerName!', success: true);

      await Future<void>.delayed(const Duration(seconds: 1));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _showResult('Could not read the QR code.', success: false);
    }
  }

  void _showResult(String message, {required bool success}) {
    if (!mounted) return;
    setState(() {
      _resultMessage = message;
      _success = success;
      _processing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Camera
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
          ),

          // Overlay
          SafeArea(
            child: Column(
              children: [
                // Top bar
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: 'Close scanner',
                      ),
                      const Expanded(
                        child: Text(
                          'Scan SYNQ QR code',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: ValueListenableBuilder(
                          valueListenable: _controller,
                          builder: (_, state, _) => Icon(
                            state.torchState == TorchState.on
                                ? Icons.flash_on
                                : Icons.flash_off,
                            color: Colors.white,
                          ),
                        ),
                        onPressed: () => _controller.toggleTorch(),
                        tooltip: 'Toggle torch',
                      ),
                    ],
                  ),
                ),

                const Spacer(),

                // Viewfinder hint box
                Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),

                const SizedBox(height: 20),
                Text(
                  'Point at the other device\'s QR code',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13),
                ),

                const Spacer(),

                // Result banner
                if (_resultMessage != null)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: _success ? colorScheme.primaryContainer : colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _success ? Icons.check_circle_outline : Icons.error_outline,
                          color: _success
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _resultMessage!,
                            style: TextStyle(
                              color: _success
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.onErrorContainer,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (_processing)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                  )
                else
                  const SizedBox(height: 70),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
