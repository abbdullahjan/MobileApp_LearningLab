import 'package:flutter/material.dart';

import 'dart:async';
import 'dart:io';

import '../../core/store/conversation_store.dart';
import '../../core/models/chat.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_settings.dart';
import '../settings/accessibility_sheet.dart';
import '../../core/network/lan_service.dart';
import '../../core/models/message.dart';
import '../file_selection/file_selection_screen.dart';
import '../conversation/conversation_screen.dart';
import '../qr/qr_show_screen.dart';
import '../qr/qr_scan_screen.dart';

/// Nearby devices on the same local network.
/// Multi-select mode lets the user select several devices at once.
class NearbyDevicesScreen extends StatefulWidget {
  const NearbyDevicesScreen({super.key, this.themeSettings});
  final ThemeSettings? themeSettings;

  @override
  State<NearbyDevicesScreen> createState() => _NearbyDevicesScreenState();
}

class _NearbyDevicesScreenState extends State<NearbyDevicesScreen> {
  String _searchQuery = '';
  bool _multiSelectMode = false;
  final Set<String> _selectedIds = {};
  Timer? _scanTimer;
  bool _scanning = true;

  @override
  void initState() {
    super.initState();
    // Skip the scan when the service isn't running (e.g. in widget tests)
    // so we don't schedule async work that keeps pumpAndSettle pending.
    if (LanService.instance.isRunning) {
      _scan();
    } else {
      _scanning = false;
    }
  }

  void _scan() {
    _scanTimer?.cancel();
    LanService.instance.rescan();
    setState(() => _scanning = true);
    // Use a very short timeout when the LAN service is not running (e.g. in
    // tests) so that pumpAndSettle does not wait the full scan duration.
    final duration = LanService.instance.isRunning
        ? const Duration(seconds: 6)
        : Duration.zero;
    _scanTimer = Timer(duration, () {
      if (mounted) setState(() => _scanning = false);
    });
  }

  Future<void> _connectManually() async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final addresses = LanService.instance.localAddresses;
    final ip = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Connect by IP address'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              addresses.isEmpty
                  ? 'No local IPv4 address detected. Connect to Wi-Fi or a hotspot.'
                  : 'Your local IP: ${addresses.join(', ')}\nEnter the other phone’s IP address shown on this screen.',
            ),
            const SizedBox(height: 12),
            Form(
              key: formKey,
              child: TextFormField(
                controller: controller,
                autofocus: true,
                validator: (value) {
                  final ip = InternetAddress.tryParse(value?.trim() ?? '');
                  if (ip == null ||
                      ip.type != InternetAddressType.IPv4 ||
                      ip.isLoopback ||
                      ip.isLinkLocal ||
                      ip.isMulticast ||
                      ip.address == '0.0.0.0' ||
                      addresses.contains(ip.address)) {
                    return 'Enter the other phone’s local IPv4 address.';
                  }
                  return null;
                },
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Other phone’s IPv4 address',
                  hintText: '192.168.1.2',
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(context, controller.text);
              }
            },
            child: const Text('Connect'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (ip == null || !mounted) return;
    try {
      final found = await LanService.instance.connectByIp(ip);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            found ? 'Device found. Open its conversation below.' : 'No response. Check the IP address, network isolation, and that SYNQ is open on both phones.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is FormatException
                ? error.message
                : 'Could not connect. Check network access and try again.',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _scanTimer?.cancel();
    super.dispose();
  }

  List<NearbyDevice> get _filteredDevices {
    if (_searchQuery.isEmpty) return ConversationStore.devices;
    final q = _searchQuery.toLowerCase();
    return ConversationStore.devices
        .where(
          (d) =>
              d.name.toLowerCase().contains(q) ||
              d.deviceType.toLowerCase().contains(q),
        )
        .toList();
  }

  void _toggleSelect(String id) {
    if (!ConversationStore.devices.any((d) => d.id == id && d.isAvailable)) {
      return;
    }
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _shareSelected() async {
    final selected = _selectedIds
        .where(
          (id) =>
              ConversationStore.availabilityFor(id) ==
              PeerAvailability.connected,
        )
        .toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No selected devices are currently connected. Refresh and try again.',
          ),
        ),
      );
      return;
    }
    final files = await Navigator.of(context).push<List<Message>>(
      MaterialPageRoute(builder: (_) => const FileSelectionScreen()),
    );
    if (files == null) return;
    for (final id in selected) {
      for (final file in files) {
        if (file.localPath != null) {
          try {
            await LanService.instance.send(id, file.localPath!);
          } catch (_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Could not read a selected file. Choose it again and retry.',
                  ),
                ),
              );
            }
          }
        }
      }
    }
    if (mounted) {
      setState(() {
        _selectedIds.clear();
        _multiSelectMode = false;
      });
    }
  }

  void _toggleMultiSelect() {
    setState(() {
      _multiSelectMode = !_multiSelectMode;
      if (!_multiSelectMode) _selectedIds.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);

    final devices = _filteredDevices;
    final available = ConversationStore.devices
        .where((device) => device.isAvailable)
        .length;
    final checking = ConversationStore.devices.any(
      (device) => ConversationStore.availabilityFor(device.id) == PeerAvailability.checking,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── App bar ──────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 10, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Nearby devices',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.7,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.accessibility_new,
                  color: colorScheme.onSurface,
                ),
                tooltip: 'Accessibility options',
                onPressed: widget.themeSettings == null
                    ? null
                    : () => showAccessibilitySheet(
                        context,
                        widget.themeSettings!,
                      ),
              ),
              IconButton(
                icon: Icon(Icons.qr_code, color: colorScheme.onSurface),
                tooltip: 'Show my QR code',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const QrShowScreen()),
                ),
              ),
              IconButton(
                icon: Icon(Icons.qr_code_scanner, color: colorScheme.onSurface),
                tooltip: 'Scan QR code',
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final paired = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => const QrScanScreen(),
                    ),
                  );
                  if (!mounted) return;
                  if (paired == true) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Device paired successfully.')),
                    );
                    _scan();
                  }
                },
              ),
              IconButton(
                icon: Icon(Icons.add_link, color: colorScheme.onSurface),
                tooltip: 'Connect by IP address',
                onPressed: _connectManually,
              ),
              IconButton(
                icon: Icon(Icons.refresh, color: colorScheme.onSurface),
                tooltip: 'Refresh devices',
                onPressed: _scan,
              ),
            ],
          ),
        ),

        // ── Search bar ───────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const SizedBox(width: 13),
                Icon(Icons.search, size: 19, color: mutedColor),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search devices',
                      hintStyle: TextStyle(color: mutedColor, fontSize: 14),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    style: TextStyle(
                      fontSize: 14,
                      color: colorScheme.onSurface,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                ),
              ],
            ),
          ),
        ),

        // ── Network status card ──────────────────────────────────────────
        Container(
          margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(
                !LanService.instance.isRunning
                    ? Icons.wifi_off
                    : available > 0
                    ? Icons.devices
                    : Icons.wifi_find,
                size: 28,
                color: colorScheme.onSurface,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      !LanService.instance.isRunning
                          ? 'Discovery unavailable'
                          : available > 0
                          ? '$available device${available == 1 ? '' : 's'} connected'
                          : checking
                          ? 'Checking connection...'
                          : _scanning
                          ? 'Scanning for devices…'
                          : 'No devices found',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      !LanService.instance.isRunning
                          ? 'Check network access and reopen SYNQ.'
                          : checking && available == 0
                          ? 'Waiting for a response. Keep SYNQ open on both devices.'
                          : available == 0 && !_scanning
                          ? 'Open SYNQ on another device on the same Wi-Fi or hotspot.'
                          : 'Both devices need SYNQ open on the same Wi-Fi or hotspot.',
                      style: TextStyle(fontSize: 11, color: mutedColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // ── Section header ───────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Devices',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              Text(
                '$available available',
                style: TextStyle(fontSize: 11, color: mutedColor),
              ),
            ],
          ),
        ),

        // ── Device list ──────────────────────────────────────────────────
        Expanded(
          child: Column(
            children: [
              Expanded(
                child: devices.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _searchQuery.isNotEmpty
                                ? 'No devices match your search.'
                                : _scanning && LanService.instance.isRunning
                                ? 'Scanning for nearby devices…'
                                : 'No devices found. Keep SYNQ open on both devices and check your Wi-Fi.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: devices.length,
                        itemBuilder: (context, index) {
                          final device = devices[index];
                          final isLast = index == devices.length - 1;
                          final isSelected = _selectedIds.contains(device.id);

                          return _DeviceRow(
                            device: device,
                            isLast: isLast,
                            isSelected: isSelected,
                            multiSelectMode: _multiSelectMode,
                            mutedColor: mutedColor,
                            onTap: () {
                              if (_multiSelectMode) {
                                _toggleSelect(device.id);
                              } else {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ConversationScreen(
                                      contactName: device.name,
                                      conversationId: device.id,
                                      contactInitials: device.initials,
                                      isNearby: device.isAvailable,
                                    ),
                                  ),
                                );
                              }
                            },
                            onSelect: () => _toggleSelect(device.id),
                          );
                        },
                      ),
              ),

              // ── Hint text ────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 27,
                  vertical: 18,
                ),
                child: Text(
                  'Tap a device to open a chat, or select multiple devices to share files.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: mutedColor,
                    height: 1.5,
                  ),
                ),
              ),

              // ── Select multiple button ───────────────────────────────
              if (_multiSelectMode && _selectedIds.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 21),
                  child: FilledButton(
                    onPressed: _shareSelected,
                    child: Text('Share with ${_selectedIds.length} devices'),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(21, 0, 21, 14),
                child: OutlinedButton(
                  onPressed: _toggleMultiSelect,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    side: BorderSide(color: colorScheme.outline),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                    foregroundColor: colorScheme.onSurface,
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  child: Text(
                    _multiSelectMode
                        ? 'Cancel selection'
                        : 'Select multiple devices',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Device row ─────────────────────────────────────────────────────────────────

class _DeviceRow extends StatelessWidget {
  final NearbyDevice device;
  final bool isLast;
  final bool isSelected;
  final bool multiSelectMode;
  final Color mutedColor;
  final VoidCallback onTap;
  final VoidCallback onSelect;

  const _DeviceRow({
    required this.device,
    required this.isLast,
    required this.isSelected,
    required this.multiSelectMode,
    required this.mutedColor,
    required this.onTap,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: isLast
              ? null
              : Border(
                  bottom: BorderSide(
                    color: colorScheme.outlineVariant,
                    width: 0.8,
                  ),
                ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 9),
          child: Row(
            children: [
              // Avatar with online dot
              SizedBox(
                width: 49,
                height: 49,
                child: Stack(
                  children: [
                    Container(
                      width: 49,
                      height: 49,
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        device.initials,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (device.isAvailable)
                      Positioned(
                        right: 0,
                        bottom: 1,
                        child: Container(
                          width: 13,
                          height: 13,
                          decoration: BoxDecoration(
                            color: colorScheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colorScheme.surface,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(width: 12),

              // Name + device type
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${device.deviceType} · ${switch (ConversationStore.availabilityFor(device.id)) {
                        PeerAvailability.connected => 'Connected',
                        PeerAvailability.checking => 'Checking connection...',
                        PeerAvailability.disconnected => 'Disconnected',
                      }}',
                      style: TextStyle(fontSize: 12, color: mutedColor),
                    ),
                  ],
                ),
              ),

              // Selection checkbox
              if (multiSelectMode)
                Checkbox(
                  value: isSelected,
                  onChanged: device.isAvailable ? (_) => onSelect() : null,
                  semanticLabel: 'Select ${device.name}',
                ),
            ],
          ),
        ),
      ),
    );
  }
}
