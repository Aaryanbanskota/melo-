import 'dart:io';
import 'package:flutter/services.dart';
import 'local_account_storage.dart';

class LyricLine {
  const LyricLine({required this.timestamp, required this.text});

  final Duration? timestamp;
  final String text;
}

/// Loads synced `.lrc` lyrics next to an audio file or user-saved custom lyrics.
class LyricsService {
  LyricsService._();
  static final LyricsService instance = LyricsService._();

  static final RegExp _lrcLineRegex =
      RegExp(r'^\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\](.*)$');

  Future<List<LyricLine>> loadLyricsForTrack(
    String trackPath,
    LocalAccountStorage storage,
  ) async {
    // 1. Check user-saved custom lyrics first
    final custom = await storage.loadCustomLyrics(trackPath);
    if (custom != null && custom.trim().isNotEmpty) {
      return parseLrc(custom);
    }

    // 2. Check sibling .lrc file next to the song
    final dot = trackPath.lastIndexOf('.');
    if (dot > 0) {
      final lrcPath = '${trackPath.substring(0, dot)}.lrc';
      final lrcFile = File(lrcPath);
      if (lrcFile.existsSync()) {
        try {
          final raw = await lrcFile.readAsString();
          return parseLrc(raw);
        } catch (_) {}
      }
    }

    return const [];
  }

  /// Parses `.lrc` timestamped lines or plain-text lyrics.
  List<LyricLine> parseLrc(String raw) {
    final result = <LyricLine>[];
    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final match = _lrcLineRegex.firstMatch(trimmed);
      if (match != null) {
        final mins = int.tryParse(match.group(1) ?? '0') ?? 0;
        final secs = int.tryParse(match.group(2) ?? '0') ?? 0;
        final fracRaw = match.group(3) ?? '0';
        final ms = int.tryParse(fracRaw.padRight(3, '0').substring(0, 3)) ?? 0;
        final text = (match.group(4) ?? '').trim();
        if (text.isNotEmpty) {
          result.add(
            LyricLine(
              timestamp: Duration(minutes: mins, seconds: secs, milliseconds: ms),
              text: text,
            ),
          );
        }
      } else {
        result.add(LyricLine(timestamp: null, text: trimmed));
      }
    }
    return result;
  }

  static const MethodChannel _systemChannel =
      MethodChannel('com.example.melo/system_ui');

  /// Opens the native document picker for `.lrc` / `.txt` lyrics files and
  /// returns the file contents, or `null` if cancelled/unsupported.
  Future<String?> pickLyricsFile() async {
    if (Platform.isAndroid) {
      try {
        return await _systemChannel.invokeMethod<String>('pickLyricsFile');
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}
