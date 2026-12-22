import 'dart:convert';
import 'dart:io';

class PairingQr {
  const PairingQr(this.ip, this.port, this.token);
  final String ip;
  final int port;
  final String token;

  static PairingQr parse(String raw) {
    if (raw.length > 2048) throw const FormatException('This QR code is too large.');
    final dynamic decoded;
    try { decoded = jsonDecode(raw); } catch (_) { throw const FormatException('This is not a valid SYNQ QR code.'); }
    if (decoded is! Map || decoded['app'] != 'synq1') throw const FormatException('This is not a supported SYNQ pairing code.');
    final ip = decoded['ip'], port = decoded['port'], token = decoded['token'];
    final address = ip is String ? InternetAddress.tryParse(ip) : null;
    if (address == null || address.type != InternetAddressType.IPv4 || address.isLoopback || address.isMulticast || address.isLinkLocal || address.address == '0.0.0.0' || address.address == '255.255.255.255' || port is! int || port < 1 || port > 65535 || token is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(token)) {
      throw const FormatException('This SYNQ pairing code is invalid. Ask the other device for a new code.');
    }
    return PairingQr(ip as String, port, token);
  }
}
