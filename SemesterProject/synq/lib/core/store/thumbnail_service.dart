import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

/// Generates and caches thumbnails for image and video files.
///
/// Thumbnails are stored under `<appDocDir>/thumbnails/<hash>.jpg`.
/// The in-memory [_cache] prevents repeated disk look-ups within a session.
class ThumbnailService {
  ThumbnailService._();
  static final ThumbnailService instance = ThumbnailService._();

  static const _imageExts = {
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif',
  };
  static const _videoExts = {
    'mp4', 'mov', 'mkv', 'avi', 'webm', '3gp', 'ts',
  };

  final Map<String, String?> _cache = {};

  static bool isImage(String ext) =>
      _imageExts.contains(ext.toLowerCase().replaceAll('.', ''));

  static bool isVideo(String ext) =>
      _videoExts.contains(ext.toLowerCase().replaceAll('.', ''));

  static bool supportsPreview(String ext) =>
      isImage(ext) || isVideo(ext);

  /// Returns the local path of a cached thumbnail, or null if unavailable.
  ///
  /// For images the original file *is* the thumbnail (displayed via [Image]).
  /// For videos we generate a JPEG using [video_thumbnail].
  Future<String?> thumbnailFor(String? localPath, String ext) async {
    if (localPath == null) return null;
    // Content URIs (content://) can't be directly read by thumbnail libs.
    if (localPath.startsWith('content://')) return null;
    if (!File(localPath).existsSync()) return null;

    final key = '$localPath|$ext';
    if (_cache.containsKey(key)) return _cache[key];

    String? result;
    try {
      if (isImage(ext)) {
        result = localPath; // show the file itself as the thumbnail
      } else if (isVideo(ext)) {
        result = await _videoThumbnail(localPath);
      }
    } catch (e) {
      debugPrint('ThumbnailService: failed for $localPath — $e');
      result = null;
    }

    _cache[key] = result;
    return result;
  }

  Future<String?> _videoThumbnail(String videoPath) async {
    final cacheDir = Directory(
      p.join((await getApplicationDocumentsDirectory()).path, 'thumbnails'),
    );
    await cacheDir.create(recursive: true);

    // Use a stable filename derived from the source path.
    final hash = videoPath.hashCode.toRadixString(16);
    final dest = p.join(cacheDir.path, '$hash.jpg');

    if (File(dest).existsSync()) return dest;

    final result = await VideoThumbnail.thumbnailFile(
      video: videoPath,
      thumbnailPath: dest,
      imageFormat: ImageFormat.JPEG,
      maxWidth: 320,
      quality: 70,
    );
    return result;
  }

  void clearCache() => _cache.clear();
}
