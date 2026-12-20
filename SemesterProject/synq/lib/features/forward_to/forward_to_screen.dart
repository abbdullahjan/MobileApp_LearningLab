import 'package:flutter/material.dart';

import '../../core/store/conversation_store.dart';
import '../../core/theme/app_colors.dart';

/// Forward To screen — lets the user pick multiple available recipients
/// (recent chats and nearby devices) to forward a file to.
///
/// Pops with a [List<String>] of selected recipient names, or nothing when
/// cancelled.
class ForwardToScreen extends StatefulWidget {
  /// Number of files being forwarded (shown in the summary bar).
  final int fileCount;

  const ForwardToScreen({super.key, this.fileCount = 1});

  @override
  State<ForwardToScreen> createState() => _ForwardToScreenState();
}

class _ForwardToScreenState extends State<ForwardToScreen> {
  String _searchQuery = '';
  final Set<String> _selectedNames = {};

  @override
  void initState() {
    super.initState();
    ConversationStore.changes.addListener(_refresh);
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _selectedNames.removeWhere(
        (id) =>
            ConversationStore.availabilityFor(id) != PeerAvailability.connected,
      );
    });
  }

  @override
  void dispose() {
    ConversationStore.changes.removeListener(_refresh);
    super.dispose();
  }

  List<_Recipient> get _chatRecipients {
    return ConversationStore.chats
        .map(
          (c) => _Recipient(
            id: c.id,
            name: c.name,
            initials: c.initials,
            isAvailable: c.isNearby,
          ),
        )
        .toList();
  }

  List<_Recipient> get _deviceRecipients {
    final chatNames = ConversationStore.chats.map((c) => c.id).toSet();
    return ConversationStore.devices
        .where((d) => !chatNames.contains(d.id))
        .map(
          (d) => _Recipient(
            id: d.id,
            name: d.name,
            initials: d.initials,
            isAvailable: d.isAvailable,
          ),
        )
        .toList();
  }

  List<_Recipient> _filtered(List<_Recipient> recipients) {
    if (_searchQuery.isEmpty) return recipients;
    final q = _searchQuery.toLowerCase();
    return recipients.where((r) => r.name.toLowerCase().contains(q)).toList();
  }

  void _toggle(_Recipient r) {
    if (!r.isAvailable) return; // disconnected recipients cannot be selected
    setState(() {
      if (_selectedNames.contains(r.id)) {
        _selectedNames.remove(r.id);
      } else {
        _selectedNames.add(r.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);

    final chats = _filtered(_chatRecipients);
    final devices = _filtered(_deviceRecipients);
    final selectedCount = _selectedNames.length;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── App bar ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(5, 0, 10, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.chevron_left,
                      color: colorScheme.onSurface,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Back',
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Forward to',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        if (selectedCount > 0)
                          Text(
                            '$selectedCount selected',
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── Search bar ───────────────────────────────────────────────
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
                          hintText: 'Search people or devices',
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

            // ── Recipient lists ──────────────────────────────────────────
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  _SectionHeader(label: 'Recent chats'),
                  ...chats.map(
                    (r) => _RecipientRow(
                      recipient: r,
                      selected: _selectedNames.contains(r.id),
                      mutedColor: mutedColor,
                      onToggle: () => _toggle(r),
                    ),
                  ),
                  _SectionHeader(label: 'Nearby devices'),
                  ...devices.map(
                    (r) => _RecipientRow(
                      recipient: r,
                      selected: _selectedNames.contains(r.id),
                      mutedColor: mutedColor,
                      onToggle: () => _toggle(r),
                    ),
                  ),
                ],
              ),
            ),

            // ── Summary bar ─────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                border: Border(
                  top: BorderSide(
                    color: colorScheme.outlineVariant,
                    width: 0.8,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selectedCount == 0
                              ? 'No recipients selected'
                              : [..._chatRecipients, ..._deviceRecipients]
                                    .where((r) => _selectedNames.contains(r.id))
                                    .map((r) => r.name)
                                    .join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '$selectedCount recipient${selectedCount == 1 ? '' : 's'} · ${widget.fileCount} file${widget.fileCount == 1 ? '' : 's'}',
                          style: TextStyle(fontSize: 11, color: mutedColor),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: selectedCount > 0
                        ? () =>
                              Navigator.of(context).pop(_selectedNames.toList())
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      disabledBackgroundColor: colorScheme.onSurface.withValues(
                        alpha: 0.12,
                      ),
                      foregroundColor: colorScheme.onPrimary,
                      disabledForegroundColor: colorScheme.onSurface.withValues(
                        alpha: 0.38,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      minimumSize: const Size(0, 46),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.shortcut, size: 17),
                    label: const Text('Forward'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Section header ─────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String label;

  const _SectionHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: colorScheme.onSurface,
        ),
      ),
    );
  }
}

// ── Recipient model ────────────────────────────────────────────────────────────

class _Recipient {
  final String id;
  final String name;
  final String initials;
  final bool isAvailable;

  const _Recipient({
    required this.id,
    required this.name,
    required this.initials,
    required this.isAvailable,
  });
}

// ── Recipient row ──────────────────────────────────────────────────────────────

class _RecipientRow extends StatelessWidget {
  final _Recipient recipient;
  final bool selected;
  final Color mutedColor;
  final VoidCallback onToggle;

  const _RecipientRow({
    required this.recipient,
    required this.selected,
    required this.mutedColor,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: recipient.isAvailable ? onToggle : null,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        margin: selected
            ? const EdgeInsets.symmetric(vertical: 2)
            : EdgeInsets.zero,
        decoration: BoxDecoration(
          color: selected
              ? colorScheme.primaryContainer.withValues(alpha: 0.6)
              : Colors.transparent,
          borderRadius: selected ? BorderRadius.circular(12) : null,
        ),
        child: Opacity(
          opacity: 1.0,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
            child: Row(
              children: [
                // Avatar with online dot when available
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
                          recipient.initials,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (recipient.isAvailable)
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

                // Name + availability subtitle
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recipient.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        ConversationStore.availabilityFor(recipient.id) ==
                                PeerAvailability.checking
                            ? 'Checking connection...'
                            : recipient.isAvailable
                            ? 'Available on local network'
                            : 'Not connected',
                        style: TextStyle(fontSize: 11, color: mutedColor),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // Selection checkbox (disabled style when not connected)
                Checkbox(
                  value: selected,
                  onChanged: recipient.isAvailable ? (_) => onToggle() : null,
                  semanticLabel: 'Select ${recipient.name}',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
