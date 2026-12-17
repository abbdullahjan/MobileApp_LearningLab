import 'package:flutter/material.dart';

import '../../core/constants/mock_data.dart';
import '../../core/models/chat.dart';
import '../../core/theme/app_colors.dart';
import '../conversation/conversation_screen.dart';

/// Nearby Devices screen — shows mock devices on the same local network.
/// Multi-select mode lets the user select several devices at once.
class NearbyDevicesScreen extends StatefulWidget {
  const NearbyDevicesScreen({super.key});

  @override
  State<NearbyDevicesScreen> createState() => _NearbyDevicesScreenState();
}

class _NearbyDevicesScreenState extends State<NearbyDevicesScreen> {
  String _searchQuery = '';
  bool _multiSelectMode = false;
  final Set<String> _selectedIds = {};

  List<NearbyDevice> get _filteredDevices {
    if (_searchQuery.isEmpty) return MockData.nearbyDevices;
    final q = _searchQuery.toLowerCase();
    return MockData.nearbyDevices
        .where((d) =>
            d.name.toLowerCase().contains(q) ||
            d.deviceType.toLowerCase().contains(q))
        .toList();
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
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
        ? AppColors.graphite.withValues(alpha: 0.5)
        : AppColors.platinum.withValues(alpha: 0.6);

    final devices = _filteredDevices;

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
                icon: Icon(Icons.refresh, color: colorScheme.onSurface),
                tooltip: 'Refresh devices',
                onPressed: () => setState(() {}),
              ),
            ],
          ),
        ),

        // ── Search bar ───────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Container(
            height: 45,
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
              Icon(Icons.wifi, size: 28, color: colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Connected to local network',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Devices on the same Wi-Fi or hotspot',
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
                  'Available devices',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              Text(
                '${devices.length} found',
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
                child: ListView.builder(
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
                      '${device.deviceType} · ${device.isAvailable ? 'Available' : 'Busy'}',
                      style: TextStyle(fontSize: 12, color: mutedColor),
                    ),
                  ],
                ),
              ),

              // Selection checkbox
              GestureDetector(
                onTap: onSelect,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 23,
                  height: 23,
                  decoration: BoxDecoration(
                    color: isSelected ? colorScheme.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: isSelected ? colorScheme.primary : mutedColor,
                      width: 1.5,
                    ),
                  ),
                  child: isSelected
                      ? Icon(
                          Icons.check,
                          size: 15,
                          color: colorScheme.onPrimary,
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
