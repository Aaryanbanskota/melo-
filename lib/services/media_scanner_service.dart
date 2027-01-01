import 'dart:io';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../models/media_item.dart';

class MediaScanResult {
  const MediaScanResult({
    required this.allItems,
    required this.newlyAddedItems,
  });

  final List<MediaItem> allItems;
  final List<MediaItem> newlyAddedItems;
}

/// Lightning-fast, Isolate-powered local media scanner that auto-detects
/// audio and video files across Linux, Android, iOS, and Windows without
/// requiring the user to manually pick a folder.
class MediaScannerService {
  static const Set<String> audioExtensions = {
    'mp3',
    'm4a',
    'aac',
    'flac',
    'wav',
    'ogg',
    'opus',
    'wma',
    'alac',
    'aiff',
    'aif',
    'amr',
    'mid',
    'midi',
    'mka',
    'm4b',
    'm4p',
    'ac3',
    'dts',
    'wv',
    'ape',
    'oga',
    'spx',
    'caf',
  };

  static const Set<String> videoExtensions = {
    'mp4',
    'mkv',
    'webm',
    'mov',
    'avi',
    'm4v',
    'gif',
    '3gp',
    '3g2',
    'flv',
    'wmv',
    'mpg',
    'mpeg',
    'm2ts',
    'mts',
    'vob',
    'ogv',
    'f4v',
  };

  static const Set<String> _ignoredDirNames = {
    'node_modules',
    '.git',
    '.cache',
    '.gradle',
    'android',
    'cache',
    'tmp',
    'temp',
    'build',
    'dist',
    'target',
    'venv',
    '__pycache__',
    'thumbnails',
    '.thumbnails',
    'logs',
    'sdk',
    'flutter',
    'pods',
    'deriveddata',
  };

  static const MethodChannel _permChannel =
      MethodChannel('com.example.melo/permissions');

  /// Requests Android runtime media permissions before scanning device folders.
  Future<bool> ensureMediaPermissions() async {
    if (!Platform.isAndroid) return true;
    try {
      final granted =
          await _permChannel.invokeMethod<bool>('requestMediaPermissions');
      return granted ?? false;
    } catch (_) {
      return true;
    }
  }

  /// Discovers standard media directories for the current OS.
  Future<List<String>> resolveDefaultScanRoots() async {
    final roots = <String>{};

    if (Platform.isLinux || Platform.isMacOS) {
      final home = Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        roots.addAll([
          '$home/Music',
          '$home/Videos',
          '$home/Downloads',
        ]);
      }
    } else if (Platform.isWindows) {
      final profile = Platform.environment['USERPROFILE'];
      if (profile != null && profile.isNotEmpty) {
        roots.addAll([
          '$profile\\Music',
          '$profile\\Videos',
          '$profile\\Downloads',
        ]);
      }
    } else if (Platform.isAndroid) {
      roots.addAll([
        '/storage/emulated/0/Music',
        '/storage/emulated/0/Download',
        '/storage/emulated/0/Downloads',
        '/storage/emulated/0/Movies',
        '/storage/emulated/0/Videos',
        '/storage/emulated/0/DCIM',
        '/storage/emulated/0/Audio',
        '/storage/emulated/0/Podcasts',
      ]);
      try {
        final ext = await getExternalStorageDirectory();
        if (ext != null) roots.add(ext.path);
      } catch (_) {}
    } else if (Platform.isIOS) {
      try {
        final docs = await getApplicationDocumentsDirectory();
        roots.add(docs.path);
      } catch (_) {}
    }

    return roots.toList();
  }

  /// Scans all default device directories in a background Isolate and returns
  /// both the full sorted library and any newly discovered files compared to [knownPaths].
  Future<MediaScanResult> scanDevice({
    Set<String> knownPaths = const {},
    bool detectNewFiles = true,
    List<String>? customRoots,
  }) async {
    if (customRoots == null) {
      await ensureMediaPermissions();
    }
    final roots = customRoots ?? await resolveDefaultScanRoots();
    final minAudioVideoBytes = customRoots == null ? 10240 : 1;
    final items = await Isolate.run(
      () => _scanRootsSync(roots, minAudioVideoBytes: minAudioVideoBytes),
    );

    final newlyAdded = detectNewFiles
        ? items.where((item) => !knownPaths.contains(item.path)).toList()
        : const <MediaItem>[];

    return MediaScanResult(
      allItems: items,
      newlyAddedItems: newlyAdded,
    );
  }

  static List<MediaItem> _scanRootsSync(
    List<String> roots, {
    int minAudioVideoBytes = 10240,
  }) {
    final seenPaths = <String>{};
    final results = <MediaItem>[];

    for (final rootPath in roots) {
      final dir = Directory(rootPath);
      if (!dir.existsSync()) continue;
      _walkDirectory(
        dir,
        0,
        seenPaths,
        results,
        minAudioVideoBytes: minAudioVideoBytes,
      );
    }

    results.sort((a, b) => b.modifiedMs.compareTo(a.modifiedMs));
    return results;
  }

  static void _walkDirectory(
    Directory dir,
    int depth,
    Set<String> seenPaths,
    List<MediaItem> results, {
    int minAudioVideoBytes = 10240,
  }) {
    if (depth > 6) return;

    List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }

    for (final entity in entries) {
      if (entity is Directory) {
        final name = _baseName(entity.path);
        if (name.startsWith('.') ||
            _ignoredDirNames.contains(name.toLowerCase())) {
          continue;
        }
        _walkDirectory(
          entity,
          depth + 1,
          seenPaths,
          results,
          minAudioVideoBytes: minAudioVideoBytes,
        );
      } else if (entity is File) {
        final path = entity.path;
        final fileName = _baseName(path);
        if (fileName.startsWith('.') || seenPaths.contains(path)) continue;

        final ext = _extensionOf(path);
        final MediaType? type;
        if (audioExtensions.contains(ext)) {
          type = MediaType.audio;
        } else if (videoExtensions.contains(ext)) {
          type = MediaType.video;
        } else {
          type = null;
        }
        if (type == null) continue;

        FileStat? stat;
        try {
          stat = entity.statSync();
        } catch (_) {}
        final minBytes = ext == 'gif'
            ? (minAudioVideoBytes > 1 ? 2048 : 1)
            : minAudioVideoBytes;
        if (stat == null || stat.size < minBytes) continue;

        seenPaths.add(path);

        final parsed = _parseTitleAndArtist(_baseName(path));
        final tags = type == MediaType.audio && ext == 'mp3'
            ? _readMp3TagsSync(entity)
            : const <String, String>{};
        final title = (tags['title']?.isNotEmpty ?? false)
            ? tags['title']!
            : parsed.$1;
        final artist = (tags['artist']?.isNotEmpty ?? false)
            ? tags['artist']!
            : parsed.$2;
        final album = (tags['album']?.isNotEmpty ?? false)
            ? tags['album']!
            : 'Unknown Album';
        final folder = _parentFolderName(path);

        results.add(
          MediaItem(
            path: path,
            title: title,
            artist: artist,
            album: album,
            folder: folder,
            type: type,
            extension: ext,
            modifiedMs: stat.modified.millisecondsSinceEpoch,
            sizeBytes: stat.size,
          ),
        );
      }
    }
  }

  static String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx == -1 ? normalized : normalized.substring(idx + 1);
  }

  static String _extensionOf(String path) {
    final name = _baseName(path);
    final dot = name.lastIndexOf('.');
    if (dot == -1 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  static String _parentFolderName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final lastSlash = normalized.lastIndexOf('/');
    if (lastSlash <= 0) return 'Local';
    final parentPath = normalized.substring(0, lastSlash);
    final prevSlash = parentPath.lastIndexOf('/');
    return prevSlash == -1 ? parentPath : parentPath.substring(prevSlash + 1);
  }

  /// Fast pure-Dart ID3v2 (TIT2, TPE1, TALB) + ID3v1 tag reader for MP3 files.
  static Map<String, String> _readMp3TagsSync(File file) {
    final out = <String, String>{};
    RandomAccessFile? raf;
    try {
      final len = file.lengthSync();
      if (len < 16) return out;
      raf = file.openSync(mode: FileMode.read);
      final head = raf.readSync(10);
      if (head.length == 10 &&
          head[0] == 0x49 &&
          head[1] == 0x44 &&
          head[2] == 0x33) {
        final version = head[3];
        final tagSize = ((head[6] & 0x7F) << 21) |
            ((head[7] & 0x7F) << 14) |
            ((head[8] & 0x7F) << 7) |
            (head[9] & 0x7F);
        final data = raf.readSync(tagSize.clamp(0, 512 * 1024));
        int pos = 0;
        while (pos + 10 < data.length) {
          if (data[pos] == 0) break;
          final frameId = String.fromCharCodes(data.sublist(pos, pos + 4));
          final frameSize = version == 4
              ? ((data[pos + 4] & 0x7F) << 21) |
                  ((data[pos + 5] & 0x7F) << 14) |
                  ((data[pos + 6] & 0x7F) << 7) |
                  (data[pos + 7] & 0x7F)
              : (data[pos + 4] << 24) |
                  (data[pos + 5] << 16) |
                  (data[pos + 6] << 8) |
                  data[pos + 7];
          pos += 10;
          if (frameSize <= 0 || pos + frameSize > data.length) break;
          if (frameId == 'TIT2' || frameId == 'TPE1' || frameId == 'TALB') {
            final text = _decodeId3Text(data.sublist(pos, pos + frameSize));
            if (text.isNotEmpty) {
              if (frameId == 'TIT2') out['title'] = text;
              if (frameId == 'TPE1') out['artist'] = text;
              if (frameId == 'TALB') out['album'] = text;
            }
          }
          pos += frameSize;
        }
      }

      // ID3v1 fallback at last 128 bytes if title/artist still missing
      if ((!out.containsKey('title') || !out.containsKey('artist')) &&
          len >= 128) {
        raf.setPositionSync(len - 128);
        final tail = raf.readSync(128);
        if (tail.length == 128 &&
            tail[0] == 0x54 &&
            tail[1] == 0x41 &&
            tail[2] == 0x47) {
          String cleanStr(int start, int end) =>
              String.fromCharCodes(tail.sublist(start, end))
                  .replaceAll('\x00', '')
                  .trim();
          final t = cleanStr(3, 33);
          final a = cleanStr(33, 63);
          final al = cleanStr(63, 93);
          if (!out.containsKey('title') && t.isNotEmpty) out['title'] = t;
          if (!out.containsKey('artist') && a.isNotEmpty) out['artist'] = a;
          if (!out.containsKey('album') && al.isNotEmpty) out['album'] = al;
        }
      }
    } catch (_) {} finally {
      raf?.closeSync();
    }
    return out;
  }

  static String _decodeId3Text(List<int> bytes) {
    if (bytes.length <= 1) return '';
    final enc = bytes[0];
    final payload = bytes.sublist(1);
    if (enc == 1 || enc == 2) {
      // UTF-16: strip BOM and decode code units
      var start = 0;
      var bigEndian = enc == 2;
      if (payload.length >= 2 && payload[0] == 0xFF && payload[1] == 0xFE) {
        bigEndian = false;
        start = 2;
      } else if (payload.length >= 2 &&
          payload[0] == 0xFE &&
          payload[1] == 0xFF) {
        bigEndian = true;
        start = 2;
      }
      final units = <int>[];
      for (int i = start; i + 1 < payload.length; i += 2) {
        final unit = bigEndian
            ? (payload[i] << 8) | payload[i + 1]
            : payload[i] | (payload[i + 1] << 8);
        if (unit == 0) break;
        units.add(unit);
      }
      return String.fromCharCodes(units).trim();
    }
    return String.fromCharCodes(payload).replaceAll('\x00', '').trim();
  }

  static (String, String) _parseTitleAndArtist(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
    final clean = stem.replaceAll('_', ' ').trim();
    final parts = clean.split(' - ');
    if (parts.length >= 2) {
      return (parts.sublist(1).join(' - ').trim(), parts.first.trim());
    }
    return (clean.isEmpty ? fileName : clean, 'Local Media');
  }
}
