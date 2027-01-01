import 'dart:io';
import 'package:flutter/scheduler.dart';

/// Lightweight frame-timing & operation latency monitor.
/// Triggers [onHighLatency] at most once per session when sustained jank occurs,
/// and cleans up its callback cleanly on [dispose].
class LatencyMonitor {
  LatencyMonitor({required this.onHighLatency});

  static const String appVersion = '1.0.0+1';
  static const String githubRepoUrl = 'https://github.com/Aaryanbanskota/melo-';

  final void Function(int peakMs) onHighLatency;

  DateTime? _startedAt;
  int _severeFrames = 0;
  int _peakMs = 0;
  bool _triggered = false;
  bool _registered = false;

  void start() {
    if (_registered) return;
    _startedAt = DateTime.now();
    _registered = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void _onTimings(List<FrameTiming> timings) {
    if (_triggered) return;
    final started = _startedAt;
    if (started == null ||
        DateTime.now().difference(started).inSeconds < 4) {
      return;
    }
    for (final t in timings) {
      final totalMs = t.totalSpan.inMilliseconds;
      if (totalMs > 140) {
        _severeFrames++;
        if (totalMs > _peakMs) _peakMs = totalMs;
        if (_severeFrames >= 10) {
          _triggered = true;
          onHighLatency(_peakMs);
          break;
        }
      }
    }
  }

  void recordOperationLatency(Duration elapsed) {
    if (_triggered) return;
    final ms = elapsed.inMilliseconds;
    if (ms > 1500) {
      _triggered = true;
      onHighLatency(ms);
    }
  }

  static String buildGitHubIssueUrl(int peakMs) {
    final title = Uri.encodeComponent(
      'Latency problem in Melo v$appVersion (${peakMs}ms)',
    );
    final body = Uri.encodeComponent(
      '### Environment\n'
      '- **App Version**: v$appVersion\n'
      '- **Platform**: ${Platform.operatingSystem}\n'
      '- **Peak Latency**: ${peakMs}ms\n\n'
      '### Details\n'
      'Detected UI/playback latency during normal usage.\n',
    );
    return '$githubRepoUrl/issues/new?title=$title&body=$body';
  }

  void dispose() {
    if (_registered) {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
      _registered = false;
    }
  }
}
