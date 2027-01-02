import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

enum ProblemKind {
  layoutOverflow('Layout Overflow'),
  frameworkError('Flutter Framework Error'),
  uncaughtAsyncError('Uncaught Async Error'),
  playbackFailure('Playback Error'),
  highLatency('High UI Latency');

  const ProblemKind(this.label);
  final String label;
}

class AppProblemReport {
  AppProblemReport({
    required this.kind,
    required this.summary,
    this.peakMs,
    this.severeFrameCount,
    this.errorMessage,
    this.stackTrace,
    this.widgetContext,
    this.library,
    this.activeTrack,
    this.breadcrumbs = const [],
    DateTime? occurredAt,
  }) : occurredAt = occurredAt ?? DateTime.now();

  final ProblemKind kind;
  final String summary;
  final int? peakMs;
  final int? severeFrameCount;
  final String? errorMessage;
  final String? stackTrace;
  final String? widgetContext;
  final String? library;
  final String? activeTrack;
  final List<String> breadcrumbs;
  final DateTime occurredAt;
}

/// Comprehensive runtime problem & latency detector.
///
/// Captures:
/// - Sustained UI frame jank & slow operations
/// - Layout overflows (`RenderFlex overflowed`, etc.)
/// - Flutter framework & uncaught async errors with stack traces
/// - Playback failures
///
/// Generates detailed developer-ready GitHub issue reports with environment,
/// active track context, breadcrumbs, and stack traces.
class LatencyMonitor {
  LatencyMonitor({
    required this.onHighLatency,
    this.onProblemDetected,
  });

  static const String appVersion = '1.0.0+1';
  static const String githubRepoUrl = 'https://github.com/Aaryanbanskota/melo-';

  final void Function(int peakMs) onHighLatency;
  final void Function(AppProblemReport report)? onProblemDetected;

  static final List<String> _breadcrumbs = <String>[];
  static String? _activeTrackContext;
  static bool _hooksInstalled = false;
  static LatencyMonitor? _activeInstance;

  DateTime? _startedAt;
  int _severeFrames = 0;
  int _peakMs = 0;
  bool _triggered = false;
  bool _problemTriggered = false;
  bool _registered = false;

  static void setActiveTrackContext(String? trackSummary) {
    _activeTrackContext = trackSummary;
  }

  static void recordBreadcrumb(String event) {
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    _breadcrumbs.add('[$ts] $event');
    if (_breadcrumbs.length > 15) {
      _breadcrumbs.removeAt(0);
    }
  }

  /// Installs global Flutter & PlatformDispatcher error hooks once.
  static void installGlobalHooks() {
    if (_hooksInstalled) return;
    _hooksInstalled = true;

    final previousOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      previousOnError?.call(details);
      _handleFlutterError(details);
    };

    final previousPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      _handleUncaughtError(error, stack);
      if (previousPlatformError != null) {
        return previousPlatformError(error, stack);
      }
      return false;
    };
  }

  static void _handleFlutterError(FlutterErrorDetails details) {
    final monitor = _activeInstance;
    if (monitor == null) return;
    final msg = details.exceptionAsString();
    final lower = msg.toLowerCase();
    final isOverflow =
        lower.contains('overflowed') || lower.contains('renderflex');

    final kind =
        isOverflow ? ProblemKind.layoutOverflow : ProblemKind.frameworkError;
    final summary = isOverflow
        ? 'UI layout overflow detected: ${_firstLine(msg)}'
        : 'Flutter framework error: ${_firstLine(msg)}';

    recordBreadcrumb('${kind.label}: ${_firstLine(msg)}');
    monitor._emitProblem(
      AppProblemReport(
        kind: kind,
        summary: summary,
        errorMessage: msg,
        stackTrace: details.stack?.toString(),
        widgetContext: details.context?.toDescription(),
        library: details.library,
        activeTrack: _activeTrackContext,
        breadcrumbs: List<String>.from(_breadcrumbs),
      ),
    );
  }

  static void _handleUncaughtError(Object error, StackTrace stack) {
    final monitor = _activeInstance;
    if (monitor == null) return;
    final msg = error.toString();
    recordBreadcrumb('Uncaught error: ${_firstLine(msg)}');
    monitor._emitProblem(
      AppProblemReport(
        kind: ProblemKind.uncaughtAsyncError,
        summary: 'Uncaught runtime error: ${_firstLine(msg)}',
        errorMessage: msg,
        stackTrace: stack.toString(),
        activeTrack: _activeTrackContext,
        breadcrumbs: List<String>.from(_breadcrumbs),
      ),
    );
  }

  void start() {
    _activeInstance = this;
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
          recordBreadcrumb(
            'Sustained UI jank detected: peak=${_peakMs}ms, frames=$_severeFrames',
          );
          onHighLatency(_peakMs);
          _emitProblem(
            AppProblemReport(
              kind: ProblemKind.highLatency,
              summary:
                  'Sustained UI frame jank detected (peak ${_peakMs}ms across $_severeFrames slow frames).',
              peakMs: _peakMs,
              severeFrameCount: _severeFrames,
              activeTrack: _activeTrackContext,
              breadcrumbs: List<String>.from(_breadcrumbs),
            ),
          );
          break;
        }
      }
    }
  }

  void recordOperationLatency(Duration elapsed, {String? operation}) {
    if (_triggered) return;
    final ms = elapsed.inMilliseconds;
    if (ms > 1500) {
      _triggered = true;
      final opLabel = operation ?? 'Background/UI operation';
      recordBreadcrumb('$opLabel took ${ms}ms');
      onHighLatency(ms);
      _emitProblem(
        AppProblemReport(
          kind: ProblemKind.highLatency,
          summary: '$opLabel exceeded latency threshold (${ms}ms).',
          peakMs: ms,
          errorMessage: 'Operation: $opLabel',
          activeTrack: _activeTrackContext,
          breadcrumbs: List<String>.from(_breadcrumbs),
        ),
      );
    }
  }

  void recordPlaybackError(String message, {String? trackTitle}) {
    recordBreadcrumb('Playback error: $message');
    _emitProblem(
      AppProblemReport(
        kind: ProblemKind.playbackFailure,
        summary: 'Playback failed${trackTitle != null ? ' for "$trackTitle"' : ''}: $message',
        errorMessage: message,
        activeTrack: trackTitle ?? _activeTrackContext,
        breadcrumbs: List<String>.from(_breadcrumbs),
      ),
    );
  }

  void _emitProblem(AppProblemReport report) {
    if (_problemTriggered) return;
    _problemTriggered = true;
    onProblemDetected?.call(report);
  }

  static String _firstLine(String input) {
    final idx = input.indexOf('\n');
    final line = idx == -1 ? input : input.substring(0, idx);
    return line.length > 140 ? '${line.substring(0, 140)}...' : line;
  }

  static String buildGitHubIssueUrl(int peakMs) {
    return buildDetailedGitHubIssueUrl(
      AppProblemReport(
        kind: ProblemKind.highLatency,
        summary:
            'Sustained UI/playback latency detected (${peakMs}ms peak frame/operation time).',
        peakMs: peakMs,
        activeTrack: _activeTrackContext,
        breadcrumbs: List<String>.from(_breadcrumbs),
      ),
    );
  }

  static String buildDetailedGitHubIssueUrl(AppProblemReport report) {
    final titleSuffix = report.peakMs != null
        ? ' (${report.peakMs}ms)'
        : '';
    final title = Uri.encodeComponent(
      '[${report.kind.label}] Melo v$appVersion$titleSuffix: ${_firstLine(report.summary)}',
    );

    final buf = StringBuffer()
      ..writeln('### Problem Summary')
      ..writeln('- **Category**: ${report.kind.label}')
      ..writeln('- **Summary**: ${report.summary}')
      ..writeln('- **Timestamp**: ${report.occurredAt.toIso8601String()}')
      ..writeln();

    buf
      ..writeln('### Environment')
      ..writeln('- **App Version**: v$appVersion')
      ..writeln(
        '- **OS**: ${Platform.operatingSystem} (${Platform.operatingSystemVersion})',
      )
      ..writeln('- **Dart Version**: ${Platform.version.split(' ').first}')
      ..writeln('- **CPU Cores**: ${Platform.numberOfProcessors}')
      ..writeln('- **Active Track**: ${report.activeTrack ?? "None"}')
      ..writeln();

    if (report.peakMs != null ||
        report.severeFrameCount != null ||
        report.widgetContext != null ||
        report.library != null) {
      buf.writeln('### Diagnostics');
      if (report.peakMs != null) {
        buf.writeln('- **Peak Latency**: ${report.peakMs}ms');
      }
      if (report.severeFrameCount != null) {
        buf.writeln('- **Severe Slow Frames (>140ms)**: ${report.severeFrameCount}');
      }
      if (report.library != null) {
        buf.writeln('- **Flutter Library**: `${report.library}`');
      }
      if (report.widgetContext != null) {
        buf.writeln('- **Widget / Render Context**: `${report.widgetContext}`');
      }
      buf.writeln();
    }

    if (report.errorMessage != null && report.errorMessage!.trim().isNotEmpty) {
      final trimmedErr = report.errorMessage!.length > 900
          ? '${report.errorMessage!.substring(0, 900)}\n... (truncated)'
          : report.errorMessage!;
      buf
        ..writeln('### Error Details')
        ..writeln('```')
        ..writeln(trimmedErr)
        ..writeln('```')
        ..writeln();
    }

    if (report.breadcrumbs.isNotEmpty) {
      buf.writeln('### Recent Breadcrumbs');
      for (final b in report.breadcrumbs) {
        buf.writeln('- $b');
      }
      buf.writeln();
    }

    if (report.stackTrace != null && report.stackTrace!.trim().isNotEmpty) {
      final lines = report.stackTrace!.trim().split('\n').take(16).join('\n');
      buf
        ..writeln('### Stack Trace (Top 16 Frames)')
        ..writeln('```')
        ..writeln(lines)
        ..writeln('```');
    }

    final body = Uri.encodeComponent(buf.toString());
    return '$githubRepoUrl/issues/new?title=$title&body=$body';
  }

  void dispose() {
    if (_activeInstance == this) {
      _activeInstance = null;
    }
    if (_registered) {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
      _registered = false;
    }
  }
}
