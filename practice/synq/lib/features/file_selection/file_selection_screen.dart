import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'dart:io';

import '../../core/models/message.dart';
import '../../core/theme/app_colors.dart';
import '../../core/store/thumbnail_service.dart';

/// File selection screen — lets the user pick one or more files from mock
/// storage before sending them in a conversation.
///
/// Returns `List<Message>` via [Navigator.pop] when the user taps Send,
/// or nothing if they cancel.
class FileSelectionScreen extends StatefulWidget {
  @visibleForTesting
  static List<SelectableFile> testFiles = const [];

  /// Pre-selects the matching filter chip when opened from the attachment sheet.
  final String initialCategory;

  const FileSelectionScreen({super.key, this.initialCategory = 'All'});

  @override
  State<FileSelectionScreen> createState() => _FileSelectionScreenState();
}

class _FileSelectionScreenState extends State<FileSelectionScreen> {
  // Device file browsing is not implemented in this checkout.
  final List<SelectableFile> _files = List.of(FileSelectionScreen.testFiles);
  late String _activeFilter;
  String _searchQuery = '';
  final Set<String> _selectedIds = {};
  bool _picking = false;

  Future<void> _browseFiles() async {
    setState(() => _picking = true);
    try {
      final selected = await FilePicker.pickFiles();
      if (selected.isEmpty) return;
      final root = Directory(
        p.join((await getApplicationDocumentsDirectory()).path, 'outgoing'),
      );
      for (final file in selected) {
        final id = '${DateTime.now().microsecondsSinceEpoch}_${_files.length}';
        final directory = Directory(p.join(root.path, id));
        await directory.create(recursive: true);
        final safeName = p.basename(file.name.replaceAll('\\', '/'));
        final target = File(p.join(directory.path, safeName));
        final sink = target.openWrite();
        try {
          await sink.addStream(file.readAsByteStream());
          await sink.close();
        } catch (_) {
          await sink.close();
          if (await target.exists()) await target.delete();
          rethrow;
        }
        final bytes = await target.length();
        final ext = (file.extension ?? '').toLowerCase();
        final category = {'jpg', 'jpeg', 'png', 'gif', 'webp'}.contains(ext)
            ? 'Photos'
            : {'mp4', 'mov', 'mkv'}.contains(ext)
            ? 'Videos'
            : ext == 'apk'
            ? 'APKs'
            : {'pdf', 'doc', 'docx', 'txt', 'xls', 'xlsx'}.contains(ext)
            ? 'Docs'
            : 'Other';
        _files.add(
          SelectableFile(
            id: id,
            name: safeName,
            size: '${(bytes / 1048576).toStringAsFixed(2)} MB',
            ext: ext,
            date: 'Now',
            category: category,
            localPath: target.path,
          ),
        );
        _selectedIds.add(id);
      }
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not select files: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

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

  List<SelectableFile> get _filteredFiles {
    var files = _files.toList();

    if (_activeFilter != 'All') {
      files = files.where((f) => f.category == _activeFilter).toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      files = files
          .where(
            (f) =>
                f.name.toLowerCase().contains(q) ||
                f.ext.toLowerCase().contains(q),
          )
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
    for (final f in _files) {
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
        _selectedIds.add(f.id);
      }
    });
  }

  void _send() {
    final selected = _files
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
            localPath: f.localPath,
          ),
        )
        .toList();

    Navigator.of(context).pop(selected);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = AppColors.graphite == colorScheme.onSurface
        ? AppColors.graphite.withValues(alpha: 0.75)
        : AppColors.platinum.withValues(alpha: 0.75);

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
                  TextButton.icon(
                    onPressed: _picking ? null : _browseFiles,
                    icon: const Icon(Icons.folder_open),
                    label: Text(_picking ? 'Loading…' : 'Browse'),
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
                      foregroundColor: colorScheme.onSurface,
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
              child: files.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _searchQuery.isNotEmpty
                              ? 'No files match your search.'
                              : 'Choose Browse to select files from your device.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: files.length,
                      itemBuilder: (context, index) {
                        final file = files[index];
                        final isSelected = _selectedIds.contains(file.id);
                        final isLast = index == files.length - 1;

                        return _FileRow(
                          file: file,
                          isSelected: isSelected,
                          isLast: isLast,
                          mutedColor: mutedColor,
                          onTap: () => _toggleFile(file.id),
                        );
                      },
                    ),
            ),

            // ── Summary bar ──────────────────────────────────────────────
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
                              style: TextStyle(fontSize: 11, color: mutedColor),
                            ),
                          ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _selectedCount > 0 ? _send : null,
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
  final SelectableFile file;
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

    return InkWell(
      onTap: onTap,
      onLongPress: onTap,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        margin: isSelected
            ? const EdgeInsets.symmetric(vertical: 2)
            : EdgeInsets.zero,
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
              // File icon / thumbnail
              _FileIcon(file: file),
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
              Checkbox(
                value: isSelected,
                onChanged: (_) => onTap(),
                semanticLabel: 'Select ${file.name}',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── File icon / thumbnail ─────────────────────────────────────────────────────

class _FileIcon extends StatefulWidget {
  final SelectableFile file;
  const _FileIcon({required this.file});

  @override
  State<_FileIcon> createState() => _FileIconState();
}

class _FileIconState extends State<_FileIcon> {
  String? _thumb;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    if (ThumbnailService.supportsPreview(widget.file.ext) &&
        widget.file.localPath != null) {
      ThumbnailService.instance
          .thumbnailFor(widget.file.localPath, widget.file.ext)
          .then((p) {
        if (mounted) setState(() { _thumb = p; _loaded = true; });
      });
    } else {
      _loaded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (_loaded && _thumb != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(_thumb!),
          width: 42,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _genericIcon(colorScheme),
        ),
      );
    }
    return _genericIcon(colorScheme);
  }

  Widget _genericIcon(ColorScheme colorScheme) {
    return Container(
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
            color: colorScheme.onSurface,
          ),
          Text(
            widget.file.ext,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
