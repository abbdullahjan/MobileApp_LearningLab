import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/models/user_profile.dart';
import '../../core/network/lan_service.dart';
import '../../core/store/database_service.dart';

/// Displays a QR code that another device can scan to initiate pairing.
///
/// Payload: `{ "app": "synq1", "ip": "<local IP>", "port": <HTTP port>, "token": "<hex>" }`
/// The token is stored in the DB, valid for 5 minutes, single-use.
class QrShowScreen extends StatefulWidget {
  const QrShowScreen({super.key});

  @override
  State<QrShowScreen> createState() => _QrShowScreenState();
}

class _QrShowScreenState extends State<QrShowScreen> {
  String? _qrData;
  DateTime? _expiresAt;
  Timer? _expiryTimer;
  bool _expired = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _qrData = null;
      _expired = false;
      _error = null;
    });
    try {
      final service = DatabaseService.instance;
      if (service == null) throw StateError('Database unavailable.');

      final addresses = LanService.instance.localAddresses;
      final port = LanService.instance.serverPort;
      if (addresses.isEmpty || port == null) {
        throw StateError(
          'Network unavailable. Connect to Wi-Fi and reopen this screen.',
        );
      }

      final random = Random.secure();
      final token = List.generate(
        32,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();

      final expires = DateTime.now().add(const Duration(minutes: 5));
      final profile = await service.profile();
      final deviceId = profile['device_id'] as String? ?? 'local';

      await service.savePairingToken(
        token: token,
        deviceId: deviceId,
        deviceName: UserProfile.displayName,
        port: port,
        expiresAt: expires,
      );

      final payload = jsonEncode({
        'app': 'synq1',
        'ip': addresses.first,
        'port': port,
        'token': token,
      });

      setState(() {
        _qrData = payload;
        _expiresAt = expires;
        _expired = false;
      });

      _expiryTimer?.cancel();
      _expiryTimer = Timer(const Duration(minutes: 5), () {
        if (mounted) setState(() => _expired = true);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text('Your QR code'),
        backgroundColor: colorScheme.surfaceContainerHighest,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Show this code to another SYNQ device',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Expires in 5 minutes · single use',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 32),

              if (_error != null)
                _ErrorCard(message: _error!, onRetry: _generate)
              else if (_expired)
                _ExpiredCard(onRefresh: _generate)
              else if (_qrData == null)
                const CircularProgressIndicator()
              else
                Column(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 20,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(16),
                      child: QrImageView(
                        data: _qrData!,
                        version: QrVersions.auto,
                        size: 220,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: Color(0xFF363132),
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: Color(0xFF363132),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _CountdownBadge(expiresAt: _expiresAt!),
                  ],
                ),

              const SizedBox(height: 32),
              OutlinedButton.icon(
                onPressed: _generate,
                icon: const Icon(Icons.refresh),
                label: const Text('Generate new code'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Countdown badge ───────────────────────────────────────────────────────────

class _CountdownBadge extends StatefulWidget {
  final DateTime expiresAt;
  const _CountdownBadge({required this.expiresAt});

  @override
  State<_CountdownBadge> createState() => _CountdownBadgeState();
}

class _CountdownBadgeState extends State<_CountdownBadge> {
  late Timer _t;
  late Duration _remaining;

  @override
  void initState() {
    super.initState();
    _remaining = widget.expiresAt.difference(DateTime.now());
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _remaining = widget.expiresAt.difference(DateTime.now()));
      }
    });
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final expired = _remaining.isNegative;
    final m = expired ? 0 : _remaining.inMinutes;
    final s = expired ? 0 : _remaining.inSeconds % 60;
    final label = expired
        ? 'Expired'
        : 'Expires in $m:${s.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: expired
            ? colorScheme.errorContainer
            : colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: expired
              ? colorScheme.onErrorContainer
              : colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

// ── Expired card ──────────────────────────────────────────────────────────────

class _ExpiredCard extends StatelessWidget {
  final VoidCallback onRefresh;
  const _ExpiredCard({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(
            Icons.timer_off_outlined,
            size: 48,
            color: colorScheme.onErrorContainer,
          ),
          const SizedBox(height: 12),
          Text(
            'QR code expired',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: colorScheme.onErrorContainer,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onRefresh,
            child: const Text('Generate new code'),
          ),
        ],
      ),
    );
  }
}

// ── Error card ────────────────────────────────────────────────────────────────

class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorCard({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Icon(
            Icons.error_outline,
            size: 36,
            color: colorScheme.onErrorContainer,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: colorScheme.onErrorContainer),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
