import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../models/media_item.dart';
import 'latency_monitor.dart';
import 'local_account_storage.dart';

enum MeloRepeatMode { off, all, one }

/// Manages ultra-fast, low-overhead audio & in-app video playback,
/// shuffle/repeat/mixed modes, queue management, and desktop notifications.
class PlaybackController extends ChangeNotifier {
  PlaybackController({
    this.enablePlatformAudio = true,
    this.storage,
    this.onTrackPlayed,
  }) {
    if (enablePlatformAudio && Platform.isAndroid) {
      _bgAudioChannel.setMethodCallHandler(_handleAndroidBgEvent);
    }
  }

  static const MethodChannel _bgAudioChannel =
      MethodChannel('com.example.melo/background_audio');

  final bool enablePlatformAudio;
  final LocalAccountStorage? storage;
  final VoidCallback? onTrackPlayed;

  Process? _audioProcess;
  Process? _videoFrameProcess;
  StreamSubscription<List<int>>? _frameSub;
  VideoPlayerController? _mobileController;
  Timer? _positionTimer;
  Timer? _sleepTimer;
  DateTime? _sleepTarget;
  DateTime? _playStartedAt;
  int _playGeneration = 0;
  final Random _rng = Random();

  /// Isolated position notifier so 250ms progress ticks never rebuild artwork/screens.
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);

  /// Remaining sleep timer duration (`null` when inactive).
  final ValueNotifier<Duration?> sleepRemainingNotifier = ValueNotifier(null);

  /// Latest decoded video frame bytes for in-app desktop video rendering (15fps, 480px).
  final ValueNotifier<Uint8List?> currentVideoFrame = ValueNotifier(null);

  /// Emits user-friendly error messages for corrupt, missing, or unsupported media.
  final ValueNotifier<String?> playbackErrorNotifier = ValueNotifier(null);

  bool _stopAfterCurrentTrack = false;
  bool get stopAfterCurrentTrack => _stopAfterCurrentTrack;

  MediaItem? _currentItem;
  List<MediaItem> _queue = const [];
  bool _isPlaying = false;
  bool _hasActiveBackend = false;
  bool _isPreviewOnly = false;
  bool _isSeekingMobile = false;
  bool _audioOnlyVideo = false;
  bool _crossfadeEnabled = true;
  bool _inBackground = false;
  String _eqPreset = 'Flat';
  int _bassStrength = 0;
  String _reverbPreset = 'None';
  List<double> _eqBands = [0.0, 0.0, 0.0, 0.0, 0.0];
  int? _selectedAudioStream;
  Duration? _loopA;
  Duration? _loopB;
  Duration _duration = Duration.zero;
  double _playbackSpeed = 1.0;
  double _volume = 1.0;
  bool _shuffle = false;
  MeloRepeatMode _repeatMode = MeloRepeatMode.off;
  bool _mixedMode = false;
  bool _disposed = false;

  bool get isPreviewOnly => _isPreviewOnly;
  bool get isAudioOnlyVideo => _audioOnlyVideo;
  bool get crossfadeEnabled => _crossfadeEnabled;
  String get eqPreset => _eqPreset;
  int get bassStrength => _bassStrength;
  String get reverbPreset => _reverbPreset;
  List<double> get eqBands => List.unmodifiable(_eqBands);
  int? get selectedAudioStream => _selectedAudioStream;
  Duration? get loopA => _loopA;
  Duration? get loopB => _loopB;

  void setLoopA() {
    _loopA = position;
    if (_loopB != null && _loopB! <= _loopA!) _loopB = null;
    notifyListeners();
  }

  void setLoopB() {
    _loopA ??= Duration.zero;
    if (position > _loopA!) {
      _loopB = position;
      notifyListeners();
    }
  }

  void clearABLoop() {
    _loopA = null;
    _loopB = null;
    notifyListeners();
  }

  void toggleCrossfade() {
    _crossfadeEnabled = !_crossfadeEnabled;
    notifyListeners();
  }

  /// Pauses the UI position ticker when the app is in background to save battery.
  void setAppInBackground(bool inBackground) {
    _inBackground = inBackground;
    if (inBackground) {
      _positionTimer?.cancel();
    } else if (_isPlaying) {
      _startPositionTicker();
    }
  }

  static const List<double> eqFrequencies = [62.5, 230.0, 910.0, 3600.0, 14000.0];

  static List<double> presetBandGains(String preset) {
    switch (preset) {
      case 'Bass Boost':
        return [8.0, 5.0, 0.0, -1.5, -1.0];
      case 'Vocal':
        return [-3.0, -1.5, 5.5, 4.0, 1.5];
      case 'Rock':
        return [6.0, 2.0, -2.0, 3.5, 6.0];
      case 'Pop':
        return [2.0, 4.5, 3.0, 4.0, 2.0];
      case 'Electronic':
        return [7.5, 3.0, 1.0, 4.0, 6.5];
      case 'Cinema':
        return [5.5, 2.0, 3.5, 2.5, 4.0];
      default:
        return [0.0, 0.0, 0.0, 0.0, 0.0];
    }
  }

  Future<void> setEqualizer({
    required String preset,
    required int bassStrength,
    String? reverbPreset,
    List<double>? bandGains,
  }) async {
    _eqPreset = preset;
    _bassStrength = bassStrength.clamp(0, 1000);
    if (reverbPreset != null) _reverbPreset = reverbPreset;
    if (bandGains != null && bandGains.length == 5) {
      _eqBands = List<double>.from(bandGains.map((g) => g.clamp(-12.0, 12.0)));
    } else if (preset != 'Custom') {
      _eqBands = presetBandGains(preset);
    }
    unawaited(storage?.saveEqualizer(_eqPreset, _bassStrength));
    notifyListeners();
    if (!enablePlatformAudio) return;
    if (Platform.isAndroid) {
      try {
        await _bgAudioChannel.invokeMethod('setEqualizer', {
          'preset': _eqPreset,
          'bass': _bassStrength,
          'reverb': _reverbPreset,
          'bandGains': _eqBands,
        });
      } catch (_) {}
    } else if (Platform.isLinux && _currentItem != null && _isPlaying) {
      final pos = position;
      final gen = ++_playGeneration;
      await _stopActiveBackend();
      _isPlaying = true;
      await _startLinuxPlayback(
        _currentItem!,
        startAt: pos,
        gen: gen,
        skipVideoFrames: _audioOnlyVideo,
      );
    }
  }

  Future<void> setAudioStreamIndex(int? streamIndex) async {
    _selectedAudioStream = streamIndex;
    notifyListeners();
    if (!enablePlatformAudio) return;
    if (Platform.isLinux && _currentItem != null && _isPlaying) {
      final pos = position;
      final gen = ++_playGeneration;
      await _stopActiveBackend();
      _isPlaying = true;
      await _startLinuxPlayback(
        _currentItem!,
        startAt: pos,
        gen: gen,
        skipVideoFrames: _audioOnlyVideo,
      );
    }
  }

  @visibleForTesting
  String? buildLinuxAudioFilterForTest() => _buildLinuxAudioFilter();

  String? _buildLinuxAudioFilter() {
    final filters = <String>[];
    if (_playbackSpeed != 1.0) {
      filters.add('atempo=${_playbackSpeed.toStringAsFixed(2)}');
    }
    for (int i = 0; i < eqFrequencies.length && i < _eqBands.length; i++) {
      final gain = _eqBands[i];
      if (gain.abs() >= 0.2) {
        filters.add(
          'equalizer=f=${eqFrequencies[i]}:t=q:w=1.1:g=${gain.toStringAsFixed(1)}',
        );
      }
    }
    if (_bassStrength > 0) {
      final gain = (_bassStrength / 1000.0) * 10.0;
      filters.add('bass=g=${gain.toStringAsFixed(1)}:f=85:w=0.65');
    }
    switch (_reverbPreset) {
      case 'Small Room':
        filters.add('aecho=0.8:0.85:35:0.25');
        break;
      case 'Medium Room':
        filters.add('aecho=0.8:0.88:60:0.38');
        break;
      case 'Large Hall':
        filters.add('aecho=0.8:0.9:90|130:0.45|0.35');
        break;
      case 'Plate':
        filters.add('aecho=0.8:0.92:45|75:0.5|0.4');
        break;
    }
    return filters.isEmpty ? null : filters.join(',');
  }

  void _saveCurrentResumePosition() {
    final item = _currentItem;
    if (item == null || _isPreviewOnly) return;
    if (item.isVideo || _duration.inMinutes >= 5) {
      final posMs = positionNotifier.value.inMilliseconds;
      final durMs = _duration.inMilliseconds;
      final saveMs = (durMs > 0 && posMs >= durMs - 5000) ? 0 : posMs;
      unawaited(storage?.saveResumePositionMs(item.path, saveMs));
    }
  }

  MediaItem? get currentItem => _currentItem;
  List<MediaItem> get queue => _queue;
  bool get isPlaying => _isPlaying;
  Duration get position => positionNotifier.value;
  Duration get duration => _duration;
  double get playbackSpeed => _playbackSpeed;
  double get volume => _volume;
  bool get shuffle => _shuffle;
  MeloRepeatMode get repeatMode => _repeatMode;
  bool get mixedMode => _mixedMode;
  VideoPlayerController? get mobileVideoController => _mobileController;

  Duration get remaining {
    final rem = _duration - positionNotifier.value;
    return rem.isNegative ? Duration.zero : rem;
  }

  void toggleShuffle() {
    _shuffle = !_shuffle;
    notifyListeners();
  }

  void cycleRepeatMode() {
    _repeatMode = switch (_repeatMode) {
      MeloRepeatMode.off => MeloRepeatMode.all,
      MeloRepeatMode.all => MeloRepeatMode.one,
      MeloRepeatMode.one => MeloRepeatMode.off,
    };
    if (enablePlatformAudio && Platform.isAndroid) {
      _bgAudioChannel.invokeMethod('setLoop', {
        'loop': _repeatMode == MeloRepeatMode.one,
      });
    }
    notifyListeners();
  }

  void toggleMixedMode() {
    _mixedMode = !_mixedMode;
    if (_mixedMode) {
      _shuffle = true;
      _repeatMode = MeloRepeatMode.all;
      if (enablePlatformAudio && Platform.isAndroid) {
        _bgAudioChannel.invokeMethod('setLoop', {'loop': false});
      }
    }
    notifyListeners();
  }

  void addToQueue(MediaItem item) {
    if (_queue.any((e) => e.path == item.path)) return;
    _queue = [..._queue, item];
    _persistQueue();
    notifyListeners();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _queue.length ||
        newIndex < 0 ||
        newIndex >= _queue.length) {
      return;
    }
    final mutable = List<MediaItem>.from(_queue);
    final moved = mutable.removeAt(oldIndex);
    mutable.insert(newIndex, moved);
    _queue = mutable;
    _persistQueue();
    notifyListeners();
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= _queue.length) return;
    final mutable = List<MediaItem>.from(_queue)..removeAt(index);
    _queue = mutable;
    _persistQueue();
    notifyListeners();
  }

  void restoreQueue(List<MediaItem> items, {String? currentPath}) {
    _queue = items;
    _hasActiveBackend = false;
    _isPreviewOnly = false;
    if (currentPath != null && _currentItem == null) {
      final match = items.where((e) => e.path == currentPath).toList();
      if (match.isNotEmpty) _currentItem = match.first;
    }
    notifyListeners();
  }

  void _flushListeningSeconds() {
    final started = _playStartedAt;
    final item = _currentItem;
    _playStartedAt = null;
    if (started == null || item == null || _isPreviewOnly) return;
    final secs = DateTime.now().difference(started).inSeconds.clamp(0, 7200);
    if (secs > 0) {
      unawaited(
        storage?.recordListeningEvent(item: item, secondsListened: secs),
      );
    }
  }

  void _persistQueue() {
    storage?.saveQueue(
      _queue.map((e) => e.path).toList(),
      _currentItem?.path,
    );
  }

  Future<dynamic> _handleAndroidBgEvent(MethodCall call) async {
    switch (call.method) {
      case 'next':
        await next();
        break;
      case 'previous':
        await previous();
        break;
      case 'completed':
        if (_repeatMode == MeloRepeatMode.one && _currentItem != null) {
          await playItem(_currentItem!, queue: _queue);
        } else {
          await next();
        }
        break;
      case 'stopped':
        _isPlaying = false;
        _positionTimer?.cancel();
        notifyListeners();
        break;
      case 'error':
        _isPlaying = false;
        _positionTimer?.cancel();
        playbackErrorNotifier.value =
            'Unsupported or corrupt media format: ${_currentItem?.extension.toUpperCase() ?? ''}';
        notifyListeners();
        break;
      case 'state':
        final args = call.arguments as Map?;
        if (args != null) {
          if (args['playing'] is bool) _isPlaying = args['playing'] as bool;
          if (args['durationMs'] is int && (args['durationMs'] as int) > 0) {
            _duration = Duration(milliseconds: args['durationMs'] as int);
          }
          if (_isPlaying) {
            _startPositionTicker();
          } else {
            _positionTimer?.cancel();
          }
          notifyListeners();
        }
        break;
    }
  }

  void startSleepTimer(Duration duration) {
    cancelSleepTimer();
    _sleepTarget = DateTime.now().add(duration);
    sleepRemainingNotifier.value = duration;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _sleepTarget == null) return;
      final rem = _sleepTarget!.difference(DateTime.now());
      if (rem <= Duration.zero) {
        cancelSleepTimer();
        stop();
      } else {
        sleepRemainingNotifier.value = rem;
      }
    });
    notifyListeners();
  }

  void enableEndOfTrackTimer() {
    cancelSleepTimer();
    _stopAfterCurrentTrack = true;
    notifyListeners();
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTarget = null;
    _stopAfterCurrentTrack = false;
    sleepRemainingNotifier.value = null;
    notifyListeners();
  }

  Future<void> playItem(
    MediaItem item, {
    List<MediaItem>? queue,
    bool previewOnly = false,
    bool audioOnly = false,
  }) async {
    _saveCurrentResumePosition();
    _flushListeningSeconds();
    final gen = ++_playGeneration;
    _currentItem = item;
    _isPreviewOnly = previewOnly;
    _audioOnlyVideo = audioOnly;
    _loopA = null;
    _loopB = null;
    _hasActiveBackend = false;
    if (queue != null && queue.isNotEmpty) {
      _queue = List<MediaItem>.from(queue);
    } else if (!_queue.any((e) => e.path == item.path)) {
      _queue = [item, ..._queue];
    }
    positionNotifier.value = Duration.zero;
    _duration = Duration.zero;
    currentVideoFrame.value = null;
    _isPlaying = true;
    _playStartedAt = DateTime.now();
    if (!previewOnly) {
      _persistQueue();
      unawaited(storage?.recordPlay(item.path).then((_) => onTrackPlayed?.call()));
      unawaited(storage?.recordListeningEvent(item: item, countPlay: true));
    }
    notifyListeners();

    if (!enablePlatformAudio) return;

    final file = File(item.path);
    if (!file.existsSync() || file.lengthSync() == 0) {
      _isPlaying = false;
      playbackErrorNotifier.value =
          'Cannot play "${item.title}": file is missing or empty.';
      notifyListeners();
      return;
    }
    playbackErrorNotifier.value = null;

    LatencyMonitor.setActiveTrackContext('${item.title} — ${item.artist}');
    LatencyMonitor.recordBreadcrumb('Play: ${item.title}');

    final useAndroidBgAudio = Platform.isAndroid && (item.isAudio || audioOnly);
    final stopFuture = _stopActiveBackend(
      stopAndroidService: !useAndroidBgAudio,
      waitForDispose: false,
    );
    final resumeFuture = (!previewOnly && !audioOnly && storage != null)
        ? storage!.loadResumePositionMs(item.path)
        : Future<int>.value(0);
    await stopFuture;
    final resumeMs = await resumeFuture;
    if (_disposed || gen != _playGeneration) return;
    final resumeAt = resumeMs > 5000
        ? Duration(milliseconds: resumeMs)
        : Duration.zero;

    if (Platform.isLinux) {
      await _startLinuxPlayback(
        item,
        startAt: resumeAt,
        gen: gen,
        skipVideoFrames: audioOnly,
      );
      unawaited(_probeDurationLinux(item.path, gen: gen));
    } else if (useAndroidBgAudio) {
      _hasActiveBackend = true;
      await _bgAudioChannel.invokeMethod('play', {
        'path': item.path,
        'title': item.title,
        'artist': item.artist,
        'loop': _repeatMode == MeloRepeatMode.one,
      });
      if (resumeAt > Duration.zero) {
        await _bgAudioChannel.invokeMethod('seek', {
          'ms': resumeAt.inMilliseconds,
        });
        positionNotifier.value = resumeAt;
      }
      if (_eqPreset != 'Flat' || _bassStrength > 0) {
        unawaited(
          setEqualizer(preset: _eqPreset, bassStrength: _bassStrength),
        );
      }
      _startPositionTicker();
    } else if (Platform.isAndroid || Platform.isIOS) {
      if (item.extension.toLowerCase() == 'gif') {
        // GIFs render natively as animated images on mobile; keep timer-based controls alive.
        _hasActiveBackend = true;
        _duration = const Duration(seconds: 5);
        _startPositionTicker();
        notifyListeners();
      } else {
        await _startMobilePlayback(item, gen: gen, startAt: resumeAt);
      }
    }
  }

  /// Sends a system notification on Linux showing track name & remaining duration.
  Future<void> showPlaybackNotification({String outputLabel = 'Speaker'}) async {
    final item = _currentItem;
    if (item == null || !Platform.isLinux) return;
    final rem = remaining;
    final remStr =
        '${rem.inMinutes.remainder(60).toString().padLeft(2, '0')}:${rem.inSeconds.remainder(60).toString().padLeft(2, '0')}';
    try {
      await Process.run('notify-send', [
        '-a',
        'Melo',
        item.title,
        '$outputLabel • $remStr left • ${item.artist}',
      ]);
    } catch (_) {}
  }

  Future<void> _probeDurationLinux(String path, {required int gen}) async {
    try {
      final res = await Process.run('ffprobe', [
        '-v',
        'error',
        '-show_entries',
        'format=duration',
        '-of',
        'default=noprint_wrappers=1:nokey=1',
        path,
      ]);
      if (_disposed || gen != _playGeneration) return;
      if (res.exitCode == 0) {
        final secs = double.tryParse(res.stdout.toString().trim());
        if (secs != null && secs > 0) {
          _duration = Duration(milliseconds: (secs * 1000).round());
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  Future<void> _startLinuxPlayback(
    MediaItem item, {
    required Duration startAt,
    required int gen,
    bool skipVideoFrames = false,
  }) async {
    try {
      final ssArgs = startAt > Duration.zero
          ? <String>[
              '-ss',
              (startAt.inMilliseconds / 1000.0).toStringAsFixed(2),
            ]
          : const <String>[];

      final isGif = item.extension.toLowerCase() == 'gif';

      if (!isGif) {
        final af = _buildLinuxAudioFilter();
        // Always headless (-nodisp) so no external window ever pops up.
        final proc = await Process.start('ffplay', [
          '-nodisp',
          '-autoexit',
          '-loglevel',
          'quiet',
          if (_selectedAudioStream != null) ...[
            '-ast',
            '$_selectedAudioStream',
          ],
          if (af != null) ...['-af', af],
          ...ssArgs,
          item.path,
        ]);

        if (_disposed || gen != _playGeneration) {
          proc.kill(ProcessSignal.sigkill);
          return;
        }

        _audioProcess = proc;
        _hasActiveBackend = true;
        _playStartedAt = DateTime.now();
        positionNotifier.value = startAt;
        _startPositionTicker();

        proc.exitCode.then((code) {
          if (_disposed || gen != _playGeneration || _audioProcess != proc) {
            return;
          }
          // If a video still has an active or starting frame stream (e.g. silent video),
          // keep playback controls alive instead of stopping.
          if (_videoFrameProcess != null || item.isVideo) return;
          _positionTimer?.cancel();
          final elapsed = _playStartedAt != null
              ? DateTime.now().difference(_playStartedAt!)
              : Duration.zero;

          if (code == 0 && _isPlaying && elapsed.inMilliseconds > 1200) {
            if (_stopAfterCurrentTrack) {
              _stopAfterCurrentTrack = false;
              stop();
            } else if (_repeatMode == MeloRepeatMode.one) {
              playItem(item, queue: _queue);
            } else {
              next();
            }
          } else {
            if (code != 0 && elapsed.inMilliseconds <= 1200) {
              playbackErrorNotifier.value =
                  'Unsupported or corrupt media format: ${item.extension.toUpperCase()}';
            }
            _isPlaying = false;
            notifyListeners();
          }
        });
      } else {
        _playStartedAt = DateTime.now();
        positionNotifier.value = startAt;
        _startPositionTicker();
      }

      if (item.isVideo && !skipVideoFrames) {
        unawaited(
          _startLinuxVideoFrames(
            item.path,
            ssArgs,
            gen: gen,
            loopGif: isGif,
          ),
        );
      }
    } catch (_) {
      _isPlaying = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _startLinuxVideoFrames(
    String path,
    List<String> ssArgs, {
    required int gen,
    bool loopGif = false,
  }) async {
    try {
      final vProc = await Process.start('ffmpeg', [
        '-re',
        if (loopGif) ...['-stream_loop', '-1'],
        ...ssArgs,
        '-i',
        path,
        '-r',
        '15',
        '-vf',
        'scale=480:-2',
        '-f',
        'image2pipe',
        '-vcodec',
        'mjpeg',
        '-q:v',
        '7',
        '-',
      ]);

      if (_disposed || gen != _playGeneration) {
        vProc.kill(ProcessSignal.sigterm);
        return;
      }
      _videoFrameProcess = vProc;
      _hasActiveBackend = true;

      final buffer = <int>[];
      var scanStart = 0;
      _frameSub = vProc.stdout.listen((chunk) {
        if (_disposed || gen != _playGeneration || _videoFrameProcess != vProc) {
          return;
        }
        buffer.addAll(chunk);

        while (true) {
          int start = -1;
          for (int i = scanStart; i < buffer.length - 1; i++) {
            if (buffer[i] == 0xFF && buffer[i + 1] == 0xD8) {
              start = i;
              break;
            }
          }
          if (start == -1) {
            buffer.clear();
            scanStart = 0;
            break;
          }
          int end = -1;
          for (int i = start + 2; i < buffer.length - 1; i++) {
            if (buffer[i] == 0xFF && buffer[i + 1] == 0xD9) {
              end = i + 2;
              break;
            }
          }
          if (end == -1) {
            if (start > 0) buffer.removeRange(0, start);
            scanStart = buffer.length > 2 ? buffer.length - 2 : 0;
            break;
          }
          final frame = Uint8List.fromList(buffer.sublist(start, end));
          buffer.removeRange(0, end);
          scanStart = 0;
          currentVideoFrame.value = frame;
        }
      });
    } catch (_) {}
  }

  Future<void> _startMobilePlayback(
    MediaItem item, {
    required int gen,
    Duration startAt = Duration.zero,
  }) async {
    try {
      final vc = VideoPlayerController.file(File(item.path));
      _mobileController = vc;
      await vc.initialize();
      if (_disposed || gen != _playGeneration || _mobileController != vc) {
        await vc.dispose();
        return;
      }
      _hasActiveBackend = true;
      _duration = vc.value.duration;
      if (startAt > Duration.zero && startAt < _duration) {
        await vc.seekTo(startAt);
        positionNotifier.value = startAt;
      }
      await vc.setLooping(_repeatMode == MeloRepeatMode.one);
      await vc.setPlaybackSpeed(_playbackSpeed);
      await vc.setVolume(_volume);
      _isPlaying = true;
      notifyListeners(); // Mount VideoPlayer immediately before play()
      final startedAt = DateTime.now();
      vc.addListener(() {
        if (_disposed || _mobileController != vc || _isSeekingMobile) return;
        positionNotifier.value = vc.value.position;
        if (_loopA != null && _loopB != null && vc.value.position >= _loopB!) {
          unawaited(seek(_loopA!));
        }
        final vcDur = vc.value.duration;
        if (vcDur > Duration.zero && _duration != vcDur) {
          _duration = vcDur;
        }
        // Ignore transient false isPlaying during initial 600ms buffering
        final pastWarmup =
            DateTime.now().difference(startedAt).inMilliseconds > 600;
        if (pastWarmup &&
            !vc.value.isBuffering &&
            _isPlaying != vc.value.isPlaying) {
          _isPlaying = vc.value.isPlaying;
          notifyListeners();
        }
      });
      await vc.play();
    } catch (e) {
      _hasActiveBackend = false;
      _isPlaying = false;
      _mobileController = null;
      playbackErrorNotifier.value =
          'Cannot play "${item.title}": format may not be supported on this device.';
      if (!_disposed) notifyListeners();
    }
  }

  void _startPositionTicker() {
    _positionTimer?.cancel();
    if (_inBackground) return;
    final isAndroidAudio = Platform.isAndroid &&
        ((_currentItem?.isAudio ?? false) || _audioOnlyVideo);
    _positionTimer = Timer.periodic(
      Duration(milliseconds: isAndroidAudio ? 500 : 250),
      (_) async {
        if (_disposed || !_isPlaying) return;
        if (isAndroidAudio) {
          try {
            final res = await _bgAudioChannel.invokeMethod<Map>('position');
            if (_disposed || res == null) return;
            final posMs = (res['positionMs'] as num?)?.toInt() ?? 0;
            final durMs = (res['durationMs'] as num?)?.toInt() ?? 0;
            if (durMs > 0 && _duration.inMilliseconds != durMs) {
              _duration = Duration(milliseconds: durMs);
              notifyListeners();
            }
            positionNotifier.value = Duration(milliseconds: posMs);
            if (_loopA != null &&
                _loopB != null &&
                positionNotifier.value >= _loopB!) {
              unawaited(seek(_loopA!));
            }
          } catch (_) {}
        } else {
          final stepMs = (250 * _playbackSpeed).round();
          var nextPos = positionNotifier.value + Duration(milliseconds: stepMs);
          if (_duration > Duration.zero && nextPos > _duration) {
            nextPos = _duration;
          }
          positionNotifier.value = nextPos;
          if (_loopA != null && _loopB != null && nextPos >= _loopB!) {
            unawaited(seek(_loopA!));
          }
        }
      },
    );
  }

  Future<void> togglePlayPause() async {
    if (_currentItem == null) return;
    final needsInit = !_hasActiveBackend ||
        (!Platform.isLinux &&
            !(_currentItem!.isAudio && Platform.isAndroid) &&
            _currentItem!.extension.toLowerCase() != 'gif' &&
            (_mobileController == null ||
                !_mobileController!.value.isInitialized));
    if (!_isPlaying && needsInit) {
      await playItem(
        _currentItem!,
        queue: _queue,
        previewOnly: _isPreviewOnly,
      );
      return;
    }
    _isPlaying = !_isPlaying;
    if (_isPlaying) {
      _playStartedAt = DateTime.now();
    } else {
      _flushListeningSeconds();
      _saveCurrentResumePosition();
    }
    notifyListeners();

    if (!enablePlatformAudio) return;

    if (Platform.isLinux) {
      if (_isPlaying) {
        if (_audioProcess != null || _videoFrameProcess != null) {
          try {
            _audioProcess?.kill(ProcessSignal.sigcont);
            _videoFrameProcess?.kill(ProcessSignal.sigcont);
            _startPositionTicker();
          } catch (_) {}
        } else {
          // User sought while paused (which stopped the old process); start from seeked position.
          await _startLinuxPlayback(
            _currentItem!,
            startAt: position,
            gen: ++_playGeneration,
          );
        }
      } else {
        try {
          _audioProcess?.kill(ProcessSignal.sigstop);
          _videoFrameProcess?.kill(ProcessSignal.sigstop);
          _positionTimer?.cancel();
        } catch (_) {}
      }
    } else if (Platform.isAndroid &&
        ((_currentItem?.isAudio ?? false) || _audioOnlyVideo)) {
      await _bgAudioChannel.invokeMethod('toggle');
    } else if (_mobileController != null) {
      try {
        if (_isPlaying) {
          await _mobileController!.play();
        } else {
          await _mobileController!.pause();
        }
      } catch (_) {}
    }
  }

  Future<void> seek(Duration target) async {
    final item = _currentItem;
    if (item == null) return;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (_duration > Duration.zero && target > _duration ? _duration : target);
    positionNotifier.value = clamped;

    if (!enablePlatformAudio) return;

    final file = File(item.path);
    if (!file.existsSync() || file.lengthSync() == 0) {
      _isPlaying = false;
      playbackErrorNotifier.value =
          'Cannot play "${item.title}": file is missing or empty.';
      notifyListeners();
      return;
    }
    playbackErrorNotifier.value = null;

    if (Platform.isLinux) {
      final gen = ++_playGeneration;
      final wasPlaying = _isPlaying;
      await _stopActiveBackend();
      _isPlaying = wasPlaying;
      positionNotifier.value = clamped;
      if (wasPlaying) {
        await _startLinuxPlayback(item, startAt: clamped, gen: gen);
      } else if (item.isVideo) {
        unawaited(_grabLinuxPreviewFrame(item.path, clamped, gen));
      }
    } else if (Platform.isAndroid && item.isAudio) {
      await _bgAudioChannel.invokeMethod('seek', {'ms': clamped.inMilliseconds});
    } else if (_mobileController != null) {
      _isSeekingMobile = true;
      try {
        await _mobileController!.seekTo(clamped);
        if (_disposed) return;
        positionNotifier.value = clamped;
        if (_isPlaying && !_mobileController!.value.isPlaying) {
          await _mobileController!.play();
        }
      } catch (_) {
      } finally {
        _isSeekingMobile = false;
      }
    }
  }

  Future<void> _grabLinuxPreviewFrame(
    String path,
    Duration at,
    int gen,
  ) async {
    try {
      final res = await Process.run(
        'ffmpeg',
        [
          '-ss',
          (at.inMilliseconds / 1000.0).toStringAsFixed(2),
          '-i',
          path,
          '-frames:v',
          '1',
          '-vf',
          'scale=480:-2',
          '-f',
          'image2pipe',
          '-vcodec',
          'mjpeg',
          '-q:v',
          '7',
          '-',
        ],
        stdoutEncoding: null,
      );
      if (_disposed || gen != _playGeneration) return;
      if (res.exitCode == 0 && res.stdout is List<int>) {
        final bytes = Uint8List.fromList(res.stdout as List<int>);
        if (bytes.isNotEmpty) currentVideoFrame.value = bytes;
      }
    } catch (_) {}
  }

  Future<void> seekRelative(Duration delta) => seek(position + delta);

  Future<void> setVolume(double v) async {
    _volume = v.clamp(0.0, 1.0);
    notifyListeners();
    if (!enablePlatformAudio) return;
    if (_mobileController != null) {
      try {
        await _mobileController!.setVolume(_volume);
      } catch (_) {}
    }
  }

  Future<void> setPlaybackSpeed(double speed) async {
    _playbackSpeed = speed;
    notifyListeners();
    if (!enablePlatformAudio) return;

    if (Platform.isLinux && _currentItem != null && _isPlaying) {
      final pos = position;
      final gen = ++_playGeneration;
      await _stopActiveBackend();
      _isPlaying = true;
      await _startLinuxPlayback(_currentItem!, startAt: pos, gen: gen);
    } else if (Platform.isAndroid && (_currentItem?.isAudio ?? false)) {
      try {
        await _bgAudioChannel.invokeMethod('setSpeed', {'speed': speed});
      } catch (_) {}
    } else if (_mobileController != null) {
      try {
        await _mobileController!.setPlaybackSpeed(speed);
      } catch (_) {}
    }
  }

  Future<void> next() async {
    if (_currentItem == null || _queue.isEmpty) return;
    if (_shuffle && _queue.length > 1) {
      final candidates =
          _queue.where((e) => e.path != _currentItem!.path).toList();
      final pick = candidates[_rng.nextInt(candidates.length)];
      await playItem(pick, queue: _queue, previewOnly: _isPreviewOnly);
      return;
    }
    final idx = _queue.indexWhere((e) => e.path == _currentItem!.path);
    final nextIdx = (idx + 1) % _queue.length;
    await playItem(
      _queue[nextIdx],
      queue: _queue,
      previewOnly: _isPreviewOnly,
    );
  }

  Future<void> previous() async {
    if (_currentItem == null || _queue.isEmpty) return;
    final idx = _queue.indexWhere((e) => e.path == _currentItem!.path);
    final prevIdx = idx <= 0 ? _queue.length - 1 : idx - 1;
    await playItem(
      _queue[prevIdx],
      queue: _queue,
      previewOnly: _isPreviewOnly,
    );
  }

  /// Completely stops playback and clears the active player state.
  Future<void> stop() async {
    _saveCurrentResumePosition();
    _flushListeningSeconds();
    _playGeneration++;
    _isPlaying = false;
    _hasActiveBackend = false;
    _isPreviewOnly = false;
    _currentItem = null;
    positionNotifier.value = Duration.zero;
    _duration = Duration.zero;
    currentVideoFrame.value = null;
    await _stopActiveBackend();
    if (!_disposed) notifyListeners();
  }

  Future<void> _stopActiveBackend({
    bool stopAndroidService = true,
    bool waitForDispose = true,
  }) async {
    _positionTimer?.cancel();
    await _frameSub?.cancel();
    _frameSub = null;

    for (final proc in [_audioProcess, _videoFrameProcess]) {
      if (proc != null) {
        try {
          proc.kill(ProcessSignal.sigcont);
          proc.kill(ProcessSignal.sigkill);
        } catch (_) {}
      }
    }
    _audioProcess = null;
    _videoFrameProcess = null;

    if (stopAndroidService && Platform.isAndroid) {
      if (waitForDispose) {
        try {
          await _bgAudioChannel.invokeMethod('stop');
        } catch (_) {}
      } else {
        unawaited(_bgAudioChannel.invokeMethod('stop').catchError((_) {}));
      }
    }

    final mc = _mobileController;
    _mobileController = null;
    if (mc != null) {
      if (waitForDispose) {
        try {
          await mc.dispose();
        } catch (_) {}
      } else {
        unawaited(mc.pause().then((_) => mc.dispose()).catchError((_) {}));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sleepTimer?.cancel();
    _stopActiveBackend();
    positionNotifier.dispose();
    sleepRemainingNotifier.dispose();
    currentVideoFrame.dispose();
    playbackErrorNotifier.dispose();
    super.dispose();
  }
}
