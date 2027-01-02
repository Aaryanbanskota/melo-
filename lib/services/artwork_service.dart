import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import '../models/media_item.dart';

/// Extracts and caches embedded album covers (ID3/FLAC/MP4) and video frame previews.
class ArtworkService {
  ArtworkService._();
  static final ArtworkService instance = ArtworkService._();

  final Map<String, Future<String?>> _inFlight = {};
  final Map<String, String?> _memoryCache = {};
  final Map<String, Color> _colorCache = {};
  final Map<String, int> _fallbackSlotByPath = {};
  int _nextFallbackSlot = 0;
  String? _cacheDirPath;

  /// 19 bundled offline cover images used for the first 19 tracks without
  /// embedded artwork, and as offline fallback.
  static const List<String> offlineCoverAssets = <String>[
    'assets/cover-image-offline/aguy-sleping-inplane-fild.jpg',
    'assets/cover-image-offline/bart.jpeg',
    'assets/cover-image-offline/cd-writen-thisremindmeof-you.jpg',
    'assets/cover-image-offline/cj-lesening-song-inphone.jpg',
    'assets/cover-image-offline/creative.jpeg',
    'assets/cover-image-offline/getting-hit-by-lighting.jpg',
    'assets/cover-image-offline/girl-danciing.jpg',
    'assets/cover-image-offline/guy-playing-song-with-alean.jpg',
    'assets/cover-image-offline/guy-setting-inchair-in-nuclarblast.jpg',
    'assets/cover-image-offline/jesus-lesening-song.jpg',
    'assets/cover-image-offline/monkey-posing.jpg',
    'assets/cover-image-offline/pece.jpeg',
    'assets/cover-image-offline/profilr.jpeg',
    'assets/cover-image-offline/robot-acent.jpg',
    'assets/cover-image-offline/song banner.jpeg',
    'assets/cover-image-offline/spiderman-in-pole.jpg',
    'assets/cover-image-offline/spongbob-blasting-song.jpg',
    'assets/cover-image-offline/taking-song-as-drug.jpg',
    'assets/cover-image-offline/thrasher.jpeg',
  ];

  static const int _maxConcurrentExtractions = 2;
  int _activeExtractions = 0;
  final List<Completer<void>> _extractionQueue = [];

  Future<void> _acquireSlot() async {
    if (_activeExtractions < _maxConcurrentExtractions) {
      _activeExtractions++;
      return;
    }
    final completer = Completer<void>();
    _extractionQueue.add(completer);
    await completer.future;
  }

  void _releaseSlot() {
    if (_extractionQueue.isNotEmpty) {
      final next = _extractionQueue.removeAt(0);
      next.complete();
    } else if (_activeExtractions > 0) {
      _activeExtractions--;
    }
  }

  static const _fallbackColors = <Color>[
    Color(0xFF1DB954),
    Color(0xFFC2185B),
    Color(0xFF1976D2),
    Color(0xFFE64A19),
    Color(0xFF7B1FA2),
    Color(0xFF00838F),
  ];

  /// Returns `true` if [path] has already been resolved in memory.
  bool isCached(String path) => _memoryCache.containsKey(path);

  /// Synchronously returns the cached artwork path if already resolved.
  String? getCachedSync(String path) => _memoryCache[path];

  /// Synchronously returns a cached dominant color, or deterministic fallback.
  Color getFallbackColor(String path) =>
      _fallbackColors[path.hashCode.abs() % _fallbackColors.length];

  Color? getCachedColorSync(String path) => _colorCache[path];

  /// Extracts a muted dominant color from the artwork file (fast 8x8 sample).
  Future<Color> getDominantColor(MediaItem item) async {
    if (_colorCache.containsKey(item.path)) {
      return _colorCache[item.path]!;
    }
    final fallback = getFallbackColor(item.path);
    try {
      final artPath = await getArtworkPath(item);
      if (artPath == null || artPath.isEmpty) {
        _colorCache[item.path] = fallback;
        return fallback;
      }
      final Uint8List bytes;
      if (artPath.startsWith('assets/')) {
        final data = await rootBundle.load(artPath);
        bytes = data.buffer.asUint8List();
      } else {
        bytes = await File(artPath).readAsBytes();
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 8,
        targetHeight: 8,
      );
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      frame.image.dispose();
      codec.dispose();
      if (byteData == null) return fallback;

      int r = 0, g = 0, b = 0, count = 0;
      final list = byteData.buffer.asUint8List();
      for (int i = 0; i + 3 < list.length; i += 4) {
        final pr = list[i], pg = list[i + 1], pb = list[i + 2];
        // Skip near-black pixels so the glow has rich color
        if (pr + pg + pb > 45) {
          r += pr;
          g += pg;
          b += pb;
          count++;
        }
      }
      if (count == 0) {
        _colorCache[item.path] = fallback;
        return fallback;
      }
      final color = Color.fromARGB(
        255,
        (r ~/ count).clamp(24, 220),
        (g ~/ count).clamp(24, 220),
        (b ~/ count).clamp(24, 220),
      );
      if (_colorCache.length > 2000) _colorCache.clear();
      _colorCache[item.path] = color;
      return color;
    } catch (_) {
      _colorCache[item.path] = fallback;
      return fallback;
    }
  }

  /// Returns a cached file path to an album cover or video frame preview,
  /// or `null` if the media has no cover/frames.
  Future<String?> getArtworkPath(MediaItem item) {
    if (_memoryCache.containsKey(item.path)) {
      return Future.value(_memoryCache[item.path]);
    }
    return _inFlight.putIfAbsent(item.path, () async {
      try {
        final result = await _extractAndCache(item);
        if (_memoryCache.length > 2000) _memoryCache.clear();
        _memoryCache[item.path] = result;
        return result;
      } finally {
        _inFlight.remove(item.path);
      }
    });
  }

  Future<String> _ensureCacheDir() async {
    if (_cacheDirPath != null) return _cacheDirPath!;
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/melo_artwork');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _cacheDirPath = dir.path;
    return dir.path;
  }

  Future<String?> _extractAndCache(MediaItem item) async {
    final file = File(item.path);
    if (!file.existsSync()) return null;

    final cacheDir = await _ensureCacheDir();
    final hash = md5.convert(item.path.codeUnits).toString();
    final outPath = '$cacheDir/$hash.jpg';
    final outFile = File(outPath);
    if (outFile.existsSync() && outFile.lengthSync() > 0) {
      return outPath;
    }

    if (item.isAudio) {
      await _acquireSlot();
      try {
        final bytes = await Isolate.run(() => _extractAudioCoverSync(item.path));
        if (bytes != null && bytes.isNotEmpty) {
          await outFile.writeAsBytes(bytes, flush: true);
          return outPath;
        }
        return await _resolveFallbackCover(item, cacheDir, hash);
      } finally {
        _releaseSlot();
      }
    }

    // Video frame preview via ffmpeg when available (Linux/macOS/Windows).
    if (Platform.isLinux || Platform.isMacOS || Platform.isWindows) {
      await _acquireSlot();
      try {
        final ok = await _extractVideoFrameWithFfmpeg(item.path, outPath);
        if (ok && outFile.existsSync() && outFile.lengthSync() > 0) {
          return outPath;
        }
      } finally {
        _releaseSlot();
      }
    }
    return await _resolveFallbackCover(item, cacheDir, hash);
  }

  /// Assigns one of the 19 bundled offline covers to the first 19 tracks
  /// without embedded art. For track #20+, fetches a free public cover image
  /// from Picsum Photos (no login/API key required) and caches it locally on
  /// disk, falling back to the bundled covers if offline.
  Future<String> _resolveFallbackCover(
    MediaItem item,
    String cacheDir,
    String hash,
  ) async {
    if (_fallbackSlotByPath.length > 2000) {
      _fallbackSlotByPath.clear();
    }
    final slot = _fallbackSlotByPath.putIfAbsent(
      item.path,
      () => _nextFallbackSlot++,
    );

    if (slot < offlineCoverAssets.length) {
      return offlineCoverAssets[slot];
    }

    final onlineFile = File('$cacheDir/online_$hash.jpg');
    if (onlineFile.existsSync() && onlineFile.lengthSync() > 0) {
      return onlineFile.path;
    }

    final downloaded = await _fetchAndSavePublicCover(hash, onlineFile);
    if (downloaded != null) {
      return downloaded;
    }

    return offlineCoverAssets[slot % offlineCoverAssets.length];
  }

  Future<String?> _fetchAndSavePublicCover(String seed, File targetFile) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4);
    try {
      final uri = Uri.parse('https://picsum.photos/seed/$seed/480/480');
      final request = await client.getUrl(uri).timeout(
            const Duration(seconds: 4),
          );
      final response = await request.close().timeout(
            const Duration(seconds: 5),
          );
      if (response.statusCode == HttpStatus.ok) {
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response) {
          builder.add(chunk);
        }
        final bytes = builder.takeBytes();
        if (bytes.isNotEmpty) {
          await targetFile.writeAsBytes(bytes, flush: true);
          return targetFile.path;
        }
      }
    } catch (_) {
      // Offline or rate-limited; caller falls back to bundled offline covers.
    } finally {
      client.close(force: true);
    }
    return null;
  }

  Future<bool> _extractVideoFrameWithFfmpeg(
    String videoPath,
    String outPath,
  ) async {
    try {
      var res = await Process.run(
        'ffmpeg',
        [
          '-y',
          '-ss',
          '00:00:01',
          '-i',
          videoPath,
          '-frames:v',
          '1',
          '-q:v',
          '5',
          '-vf',
          'scale=320:-1',
          outPath,
        ],
      ).timeout(const Duration(seconds: 4));
      if (res.exitCode == 0 && File(outPath).existsSync()) {
        return true;
      }
      // Fallback to first frame for very short videos (<1s)
      res = await Process.run(
        'ffmpeg',
        [
          '-y',
          '-i',
          videoPath,
          '-frames:v',
          '1',
          '-q:v',
          '5',
          '-vf',
          'scale=320:-1',
          outPath,
        ],
      ).timeout(const Duration(seconds: 4));
      return res.exitCode == 0 && File(outPath).existsSync();
    } catch (_) {
      return false;
    }
  }

  /// Pure-Dart fast embedded album cover extractor (ID3v2 APIC, FLAC PICTURE, MP4 covr).
  static Uint8List? _extractAudioCoverSync(String path) {
    RandomAccessFile? raf;
    try {
      final file = File(path);
      final len = file.lengthSync();
      if (len < 16) return null;
      raf = file.openSync(mode: FileMode.read);
      final head = raf.readSync(12);

      // 1. MP3 / ID3v2
      if (head.length >= 10 &&
          head[0] == 0x49 &&
          head[1] == 0x44 &&
          head[2] == 0x33) {
        return _parseId3v2Cover(raf, head);
      }

      // 2. FLAC
      if (head.length >= 4 &&
          head[0] == 0x66 &&
          head[1] == 0x4C &&
          head[2] == 0x61 &&
          head[3] == 0x43) {
        return _parseFlacCover(raf);
      }

      // 3. MP4 / M4A (ftyp at offset 4)
      if (head.length >= 8 &&
          head[4] == 0x66 &&
          head[5] == 0x74 &&
          head[6] == 0x79 &&
          head[7] == 0x70) {
        return _parseMp4Cover(raf, len);
      }
    } catch (_) {
      return null;
    } finally {
      raf?.closeSync();
    }
    return null;
  }

  static Uint8List? _parseId3v2Cover(RandomAccessFile raf, Uint8List head) {
    final version = head[3];
    final tagSize = ((head[6] & 0x7F) << 21) |
        ((head[7] & 0x7F) << 14) |
        ((head[8] & 0x7F) << 7) |
        (head[9] & 0x7F);
    final readLimit = tagSize.clamp(0, 4 * 1024 * 1024);
    raf.setPositionSync(10);
    final data = raf.readSync(readLimit);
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

      if (frameId == 'APIC') {
        final frame = data.sublist(pos, pos + frameSize);
        return _extractImageFromApic(frame);
      }
      pos += frameSize;
    }
    return null;
  }

  static Uint8List? _extractImageFromApic(Uint8List frame) {
    if (frame.length < 4) return null;
    final encoding = frame[0];
    int i = 1;
    // Skip MIME type (null-terminated)
    while (i < frame.length && frame[i] != 0) {
      i++;
    }
    i++; // skip null
    if (i >= frame.length) return null;
    i++; // skip picture type byte

    // Skip description (encoding 1 or 2 uses UTF-16 double-null)
    if (encoding == 1 || encoding == 2) {
      while (i + 1 < frame.length && !(frame[i] == 0 && frame[i + 1] == 0)) {
        i += 2;
      }
      i += 2;
    } else {
      while (i < frame.length && frame[i] != 0) {
        i++;
      }
      i++;
    }
    if (i >= frame.length) return null;
    return frame.sublist(i);
  }

  static Uint8List? _parseFlacCover(RandomAccessFile raf) {
    raf.setPositionSync(4);
    while (true) {
      final header = raf.readSync(4);
      if (header.length < 4) break;
      final isLast = (header[0] & 0x80) != 0;
      final blockType = header[0] & 0x7F;
      final length = (header[1] << 16) | (header[2] << 8) | header[3];
      if (blockType == 6 && length > 32 && length < 8 * 1024 * 1024) {
        final block = raf.readSync(length);
        int offset = 4; // skip picture type
        if (offset + 4 > block.length) return null;
        final mimeLen = _readUint32(block, offset);
        offset += 4 + mimeLen;
        if (offset + 4 > block.length) return null;
        final descLen = _readUint32(block, offset);
        offset += 4 + descLen + 16; // width, height, depth, indexed
        if (offset + 4 > block.length) return null;
        final picLen = _readUint32(block, offset);
        offset += 4;
        if (offset + picLen <= block.length) {
          return block.sublist(offset, offset + picLen);
        }
        return null;
      } else {
        raf.setPositionSync(raf.positionSync() + length);
      }
      if (isLast) break;
    }
    return null;
  }

  static Uint8List? _parseMp4Cover(RandomAccessFile raf, int fileLen) {
    // Search first 1MB for 'covr' atom -> 'data' atom
    final limit = fileLen.clamp(0, 1024 * 1024);
    raf.setPositionSync(0);
    final buf = raf.readSync(limit);
    for (int i = 0; i + 16 < buf.length; i++) {
      if (buf[i] == 0x63 &&
          buf[i + 1] == 0x6F &&
          buf[i + 2] == 0x76 &&
          buf[i + 3] == 0x72) {
        // Look ahead for 'data'
        for (int j = i + 4; j + 16 < buf.length && j < i + 64; j++) {
          if (buf[j] == 0x64 &&
              buf[j + 1] == 0x61 &&
              buf[j + 2] == 0x74 &&
              buf[j + 3] == 0x61) {
            final atomSize = _readUint32(buf, j - 4);
            final imgStart = j + 12;
            final imgEnd = (j - 4) + atomSize;
            if (atomSize > 16 && imgEnd <= buf.length && imgStart < imgEnd) {
              return buf.sublist(imgStart, imgEnd);
            }
          }
        }
      }
    }
    return null;
  }

  static int _readUint32(Uint8List b, int offset) =>
      (b[offset] << 24) |
      (b[offset + 1] << 16) |
      (b[offset + 2] << 8) |
      b[offset + 3];
}
