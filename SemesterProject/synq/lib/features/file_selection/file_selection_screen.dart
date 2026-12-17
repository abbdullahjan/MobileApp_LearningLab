import 'package:flutter/material.dart';

import '../../core/constants/mock_data.dart';
import '../../core/models/message.dart';
import '../../core/theme/app_colors.dart';

/// File selection screen — lets the user pick one or more files from mock
/// storage before sending them in a conversation.
///
/// Returns `List<Message>` via [Navigator.pop] when the user taps Send,
/// or nothing if they cancel.
class FileSelectionScreen extends StatefulWidget {
  /// Pre-selects the matching filter chip when opened from the attachment sheet.
  final String initialCategory;

  const FileSelectionScreen({
    super.key,
    this.initialCategory = 'All',
  });

  @override
  State<FileSelectionScreen> createState() => _FileSelectionScreenState();
}

class _FileSelectionScreenState extends State<FileSelectionScreen> {
  late String _activeFilter;
  String _searchQuery = '';
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    // Map attachment category labels to filter chip labels.
    final categoryMap = {
      'Photos': 'Photos',
      'Videos': 'Videos',
      'Documents': 'Docs',
      'Audio': 'All',
      'Apps (APKs)': 'APKs',
      'Other files': 'All',
    };
    _activeFilter = categoryMap[widget.initialCategory] ?? 'All';
  }

  List<_FileItem> get _filteredFiles {
    var files = MockData.selectableFiles.map((f) => _FileItem(file: f)).toList();

    if (_activeFilter != 'All') {
      files = files.where((f) => f.file.category == _activeFilter).toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      files = files
          .where((f) =>
              f.file.name.toLowerCase().contains(q) ||
              f.file.ext.toLowerCase().contains(q))
          .toList();
    }
    return files;
  }

  int get _selectedCount => _selectedIds.length;

  /// Total size (naive sum for display only — real sizes would need parsing).
  String get _totalSize {
    if (_selectedIds.isEmpty) return '0 MB';
    // Collect MB values for selected files; non-parseable are treated as 0.
    double total = 0;
    for (final f in MockData.selectableFiles) {
      if (_selectedIds.contains(f.id)) {
        final raw = f.size.replaceAll(' MB', '').replaceAll(',', '.');
        total += double.tryParse(raw) ?? 0;
      }
    }
    if (total >= 1000) {
      return '${(total / 1024).toStringAsFixed(1)} GB';
    }
    return '${total.toStringAsFixed(1)} MB';
  }

  void _toggleFile(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAll() {
    setState(() {
      for (final f in _filteredFiles) {
        _selectedIds.add(f.file.id);
      }
    });
  }

  void _send() {
    final selected = MockData.selectableFiles
        .where((f) => _selectedIds.contains(f.id))
        .map(
          (f) => Message(
            id: f.id,
            isOutgoing: true,
            fileName: f.name,
            fileSize: f.size,
            fileExt: f.ext,
            time: '',
            status: TransferStatus.sending,
            progress: 0.0,
          ),
        )
        .toList();

    Navigator.of(context).pop(selected);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.5)
        : AppColors.platinum.withValues(alpha: 0.6);

    final files = _filteredFiles;
    final filters = ['All', 'Photos', 'Videos', 'Docs', 'APKs'];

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
                    icon: Icon(Icons.chevron_left,
                        color: colorScheme.onSurface),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Back',
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Select files',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        if (_selectedCount > 0)
                          Text(
                            '$_selectedCount selected',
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
                          hintText: 'Search files',
                          hintStyle:
                              TextStyle(color: mutedColor, fontSize: 14),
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

            // ── Filter chips (compact) ───────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: filters.map((f) {
                    final active = _activeFilter == f;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onTap: () => setState(() => _activeFilter = f),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? colorScheme.primary
                                : colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            f,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: active
                                  ? colorScheme.onPrimary
                                  : colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),

            // ── Section header ───────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recent files',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _selectAll,
                    style: TextButton.styleFrom(
                      foregroundColor: colorScheme.primary,
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    child: const Text('Select all'),
                  ),
                ],
              ),
            ),

            // ── File list ────────────────────────────────────────────────
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: files.length,
                itemBuilder: (context, index) {
                  final item = files[index];
                  final isSelected = _selectedIds.contains(item.file.id);
                  final isLast = index == files.length - 1;

                  return _FileRow(
                    file: item.file,
                    isSelected: isSelected,
                    isLast: isLast,
                    mutedColor: mutedColor,
                    onTap: () => _toggleFile(item.file.id),
                  );
                },
              ),
            ),

            // ── Summary bar ──────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 17,
              ),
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
                          _selectedCount == 0
                              ? 'No files selected'
                              : '$_selectedCount file${_selectedCount == 1 ? '' : 's'} selected',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        if (_selectedCount > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              '$_totalSize · Original quality',
                              style: TextStyle(
                                fontSize: 11,
                                color: mutedColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _selectedCount > 0 ? _send : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      disabledBackgroundColor:
                          colorScheme.onSurface.withValues(alpha: 0.12),
                      foregroundColor: colorScheme.onPrimary,
                      disabledForegroundColor:
                          colorScheme.onSurface.withValues(alpha: 0.38),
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
                    icon: const Icon(Icons.send, size: 17),
                    iconAlignment: IconAlignment.end,
                    label: const Text('Send'),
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

// ── File row ───────────────────────────────────────────────────────────────────

class _FileRow extends StatelessWidget {
  final dynamic file; // SelectableFile
  final bool isSelected;
  final bool isLast;
  final Color mutedColor;
  final VoidCallback onTap;

  const _FileRow({
    required this.file,
    required this.isSelected,
    required this.isLast,
    required this.mutedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: isSelected ? const EdgeInsets.symmetric(vertical: 2) : EdgeInsets.zero,
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.primaryContainer.withValues(alpha: 0.6)
              : Colors.transparent,
          borderRadius: isSelected ? BorderRadius.circular(12) : null,
          border: !isSelected && !isLast
              ? Border(
                  bottom: BorderSide(
                    color: colorScheme.outlineVariant,
                    width: 0.8,
                  ),
                )
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
          child: Row(
            children: [
              // File icon
              Container(
                width: 42,
                height: 44,
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.insert_drive_file_outlined,
                      size: 19,
                      color: colorScheme.secondary,
                    ),
                    Text(
                      file.ext,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.secondary,
                        letterSpacing: 0.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // Name + size
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name,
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
                      '${file.size} · ${file.date}',
                      style: TextStyle(fontSize: 11, color: mutedColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // Checkbox
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 23,
                height: 23,
                decoration: BoxDecoration(
                  color: isSelected
                      ? colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: isSelected ? colorScheme.primary : mutedColor,
                    width: 1.5,
                  ),
                ),
                child: isSelected
                    ? Icon(Icons.check, size: 15, color: colorScheme.onPrimary)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Internal wrapper (keeps file reference typed without exposing import) ──────
class _FileItem {
  final dynamic file;
  const _FileItem({required this.file});
}
