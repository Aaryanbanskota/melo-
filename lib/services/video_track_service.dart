import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

class AudioTrackInfo {
  const AudioTrackInfo({
    required this.index,
    required this.language,
    required this.mime,
  });

  final int index;
  final String language;
  final String mime;
}

class SubtitleTrackInfo {
  const SubtitleTrackInfo({
    required this.index,
    required this.language,
    required this.mime,
  });

  final int index;
  final String language;
  final String mime;
}

class CaptionCue {
  const CaptionCue({
    required this.start,
    required this.end,
    required this.text,
  });

  final Duration start;
  final Duration end;
  final String text;
}

class VideoTracksResult {
  const VideoTracksResult({
    required this.audioTracks,
    required this.subtitleTracks,
    required this.sidecarCaptions,
  });

  final List<AudioTrackInfo> audioTracks;
  final List<SubtitleTrackInfo> subtitleTracks;
  final List<CaptionCue> sidecarCaptions;

  bool get hasAudio => audioTracks.isNotEmpty;
  bool get hasCaptions =>
      subtitleTracks.isNotEmpty || sidecarCaptions.isNotEmpty;
}

class VideoTrackService {
  VideoTrackService._();
  static final VideoTrackService instance = VideoTrackService._();

  static const _systemChannel = MethodChannel('com.example.melo/system_ui');

  static String formatLanguage(String raw) {
    final code = raw.trim().toLowerCase();
    switch (code) {
      case 'en':
      case 'eng':
        return 'English';
      case 'es':
      case 'spa':
        return 'Spanish';
      case 'hi':
      case 'hin':
        return 'Hindi';
      case 'ne':
      case 'nep':
        return 'Nepali';
      case 'fr':
      case 'fra':
      case 'fre':
        return 'French';
      case 'de':
      case 'deu':
      case 'ger':
        return 'German';
      case 'ja':
      case 'jpn':
        return 'Japanese';
      case 'ko':
      case 'kor':
        return 'Korean';
      case 'zh':
      case 'zho':
      case 'chi':
        return 'Chinese';
      case 'pt':
      case 'por':
        return 'Portuguese';
      case 'ar':
      case 'ara':
        return 'Arabic';
      case 'und':
      case '':
        return 'Default Audio';
      default:
        return code.toUpperCase();
    }
  }

  Future<VideoTracksResult> inspectVideo(String path) async {
    final audioTracks = <AudioTrackInfo>[];
    final subtitleTracks = <SubtitleTrackInfo>[];

    if (Platform.isLinux) {
      try {
        final res = await Process.run('ffprobe', [
          '-v',
          'quiet',
          '-print_format',
          'json',
          '-show_streams',
          path,
        ]).timeout(const Duration(seconds: 3));
        if (res.exitCode == 0) {
          final decoded = jsonDecode(res.stdout.toString());
          final streams = (decoded['streams'] as List?) ?? const [];
          for (final s in streams) {
            if (s is! Map) continue;
            final type = s['codec_type']?.toString() ?? '';
            final idx = (s['index'] as num?)?.toInt() ?? 0;
            final tags = s['tags'] is Map ? s['tags'] as Map : const {};
            final lang = formatLanguage(tags['language']?.toString() ?? 'und');
            final codec = s['codec_name']?.toString() ?? '';
            if (type == 'audio') {
              audioTracks.add(
                AudioTrackInfo(index: idx, language: lang, mime: codec),
              );
            } else if (type == 'subtitle') {
              subtitleTracks.add(
                SubtitleTrackInfo(index: idx, language: lang, mime: codec),
              );
            }
          }
        }
      } catch (_) {}
    } else if (Platform.isAndroid) {
      try {
        final map = await _systemChannel.invokeMethod<Map>('inspectVideoTracks', {
          'path': path,
        });
        if (map != null) {
          final rawAudio = (map['audioTracks'] as List?) ?? const [];
          for (final a in rawAudio) {
            if (a is! Map) continue;
            audioTracks.add(
              AudioTrackInfo(
                index: (a['index'] as num?)?.toInt() ?? 0,
                language: formatLanguage(a['language']?.toString() ?? 'und'),
                mime: a['mime']?.toString() ?? 'audio',
              ),
            );
          }
          final rawSubs = (map['subtitleTracks'] as List?) ?? const [];
          for (final s in rawSubs) {
            if (s is! Map) continue;
            subtitleTracks.add(
              SubtitleTrackInfo(
                index: (s['index'] as num?)?.toInt() ?? 0,
                language: formatLanguage(s['language']?.toString() ?? 'und'),
                mime: s['mime']?.toString() ?? 'subtitle',
              ),
            );
          }
        }
      } catch (_) {}
    }

    final sidecar = await _loadSidecarCaptions(path);
    return VideoTracksResult(
      audioTracks: audioTracks,
      subtitleTracks: subtitleTracks,
      sidecarCaptions: sidecar,
    );
  }

  Future<List<CaptionCue>> _loadSidecarCaptions(String videoPath) async {
    try {
      final dot = videoPath.lastIndexOf('.');
      final base = dot > 0 ? videoPath.substring(0, dot) : videoPath;
      for (final suffix in ['.srt', '.en.srt', '.vtt', '.en.vtt']) {
        final f = File('$base$suffix');
        if (await f.exists()) {
          final content = await f.readAsString();
          final parsed = parseSrtOrVtt(content);
          if (parsed.isNotEmpty) return parsed;
        }
      }
    } catch (_) {}
    return const [];
  }

  static List<CaptionCue> parseSrtOrVtt(String raw) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final blocks = normalized.split(RegExp(r'\n\s*\n'));
    final cues = <CaptionCue>[];
    final timePattern = RegExp(
      r'(\d{1,2}:)?(\d{2}):(\d{2})[,.](\d{3})\s*-->\s*(\d{1,2}:)?(\d{2}):(\d{2})[,.](\d{3})',
    );

    Duration parseMatch(RegExpMatch m, int offset) {
      final hStr = m.group(offset)?.replaceAll(':', '') ?? '0';
      final h = int.tryParse(hStr) ?? 0;
      final min = int.tryParse(m.group(offset + 1) ?? '0') ?? 0;
      final sec = int.tryParse(m.group(offset + 2) ?? '0') ?? 0;
      final ms = int.tryParse(m.group(offset + 3) ?? '0') ?? 0;
      return Duration(hours: h, minutes: min, seconds: sec, milliseconds: ms);
    }

    for (final block in blocks) {
      final lines = block.trim().split('\n');
      if (lines.isEmpty) continue;
      final timeIdx = lines.indexWhere((l) => timePattern.hasMatch(l));
      if (timeIdx == -1) continue;
      final match = timePattern.firstMatch(lines[timeIdx]);
      if (match == null) continue;
      final start = parseMatch(match, 1);
      final end = parseMatch(match, 5);
      final text = lines
          .sublist(timeIdx + 1)
          .join('\n')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .trim();
      if (text.isNotEmpty) {
        cues.add(CaptionCue(start: start, end: end, text: text));
      }
    }
    return cues;
  }

  static String? captionAt(List<CaptionCue> cues, Duration position) {
    if (cues.isEmpty) return null;
    int lo = 0;
    int hi = cues.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final c = cues[mid];
      if (position < c.start) {
        hi = mid - 1;
      } else if (position > c.end) {
        lo = mid + 1;
      } else {
        return c.text;
      }
    }
    return null;
  }

  static Future<void> openExternalUrl(String url) async {
    if (Platform.isLinux) {
      try {
        await Process.start('xdg-open', [url]);
      } catch (_) {}
    } else if (Platform.isAndroid) {
      try {
        await _systemChannel.invokeMethod('openUrl', {'url': url});
      } catch (_) {}
    }
  }
}
