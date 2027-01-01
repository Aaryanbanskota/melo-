import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../models/media_item.dart';
import '../services/playback_controller.dart';
import '../services/theme_accent.dart';

/// MX-Player-style Fullscreen Video Player with automatic portrait/landscape
/// detection, manual orientation toggle, screen lock, aspect fit, speed,
/// seekbar, volume slider, and double-tap gestures.
class FullscreenVideoPlayer extends StatefulWidget {
  const FullscreenVideoPlayer({
    super.key,
    required this.controller,
    required this.likedPathsNotifier,
    required this.onToggleLike,
  });

  final PlaybackController controller;
  final ValueListenable<Set<String>> likedPathsNotifier;
  final void Function(MediaItem item) onToggleLike;

  @override
  State<FullscreenVideoPlayer> createState() => _FullscreenVideoPlayerState();
}

class _FullscreenVideoPlayerState extends State<FullscreenVideoPlayer> {
  static const MethodChannel _systemUiChannel =
      MethodChannel('com.example.melo/system_ui');

  bool _controlsVisible = true;
  bool _locked = false;
  bool _isLandscape = false;
  BoxFit _videoFit = BoxFit.contain;
  Timer? _hideTimer;
  String? _seekIndicator;
  IconData? _hudIcon;
  double? _scrubMs;
  double _brightness = 1.0;

  @override
  void initState() {
    super.initState();
    _enterFullscreenAndAutoOrient();
    _scheduleAutoHide();
  }

  void _enterFullscreenAndAutoOrient() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    final vc = widget.controller.mobileVideoController;
    final ratio = (vc != null && vc.value.isInitialized)
        ? vc.value.aspectRatio
        : 16 / 9;
    // Portrait if height > width (ratio < 0.95); otherwise landscape.
    _isLandscape = ratio >= 0.95;
    _applyOrientation(_isLandscape);
  }

  void _applyOrientation(bool landscape) {
    if (landscape) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
  }

  void _toggleOrientation() {
    setState(() => _isLandscape = !_isLandscape);
    _applyOrientation(_isLandscape);
    _scheduleAutoHide();
  }

  void _cycleFit() {
    setState(() {
      _videoFit = switch (_videoFit) {
        BoxFit.contain => BoxFit.cover,
        BoxFit.cover => BoxFit.fill,
        _ => BoxFit.contain,
      };
    });
    _scheduleAutoHide();
  }

  String get _fitLabel => switch (_videoFit) {
        BoxFit.contain => 'Fit',
        BoxFit.cover => 'Crop',
        _ => 'Stretch',
      };

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    if (!widget.controller.isPlaying || _locked) return;
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && widget.controller.isPlaying && !_locked) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleAutoHide();
  }

  void _showHud(String label, {IconData? icon}) {
    setState(() {
      _seekIndicator = label;
      _hudIcon = icon;
    });
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (mounted && _seekIndicator == label) {
        setState(() {
          _seekIndicator = null;
          _hudIcon = null;
        });
      }
    });
  }

  void _onBrightnessDrag(double deltaY) {
    if (_locked) return;
    final next = (_brightness - (deltaY / 260)).clamp(0.05, 1.0);
    setState(() => _brightness = next);
    if (Platform.isAndroid) {
      _systemUiChannel.invokeMethod('setBrightness', {'level': next}).catchError((_) {});
    }
    _showHud(
      'Brightness ${(next * 100).round()}%',
      icon: Icons.brightness_6_rounded,
    );
  }

  void _onVolumeDrag(double deltaY) {
    if (_locked) return;
    final next = (widget.controller.volume - (deltaY / 260)).clamp(0.0, 1.0);
    widget.controller.setVolume(next);
    if (Platform.isAndroid) {
      _systemUiChannel.invokeMethod('setVolume', {'level': next}).catchError((_) {});
    }
    _showHud(
      'Volume ${(next * 100).round()}%',
      icon: next == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
    );
  }

  Future<void> _triggerAudioControl() async {
    if (Platform.isAndroid) {
      try {
        await _systemUiChannel.invokeMethod('showVolumeBar');
        return;
      } catch (_) {}
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (_, _) => Row(
              children: [
                const Icon(Icons.volume_down_rounded, color: Colors.white70),
                Expanded(
                  child: Slider(
                    value: widget.controller.volume,
                    activeColor: Colors.white,
                    onChanged: widget.controller.setVolume,
                  ),
                ),
                const Icon(Icons.volume_up_rounded, color: Colors.white70),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _fmt(Duration d) {
    final totalSecs = d.inSeconds.abs();
    final mins = (totalSecs ~/ 60).toString();
    final secs = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    if (Platform.isAndroid) {
      _systemUiChannel
          .invokeMethod('setBrightness', {'level': -1.0})
          .catchError((_) {});
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: meloAccentNotifier,
      builder: (context, accent, _) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final item = widget.controller.currentItem;
          if (item == null) {
            return const Scaffold(
              backgroundColor: Colors.black,
              body: Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            );
          }

          final vc = widget.controller.mobileVideoController;
          final showMobileVideo = (Platform.isAndroid || Platform.isIOS) &&
              vc != null &&
              vc.value.isInitialized &&
              item.extension.toLowerCase() != 'gif';
          final isGif = item.extension.toLowerCase() == 'gif';
          final durMs = widget.controller.duration.inMilliseconds;

          return Scaffold(
            backgroundColor: Colors.black,
            body: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Video / GIF / Desktop Frame Surface + Brightness Dim Layer
                Center(
                  child: _buildVideoSurface(item, showMobileVideo, vc, isGif),
                ),
                if (_brightness < 0.99)
                  IgnorePointer(
                    child: Container(
                      color: Colors.black.withValues(
                        alpha: ((1.0 - _brightness) * 0.7).clamp(0.0, 0.7),
                      ),
                    ),
                  ),

                // 2. Tap, Double-tap & Vertical Swipe (Left=Brightness, Right=Volume)
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: _toggleControls,
                        onVerticalDragUpdate: _locked
                            ? null
                            : (d) => _onBrightnessDrag(d.delta.dy),
                        onDoubleTap: _locked
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                widget.controller.seekRelative(
                                  const Duration(seconds: -10),
                                );
                                _showHud('-10s', icon: Icons.fast_rewind_rounded);
                              },
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: _toggleControls,
                        onDoubleTap: _locked
                            ? null
                            : () {
                                HapticFeedback.lightImpact();
                                widget.onToggleLike(item);
                                _showHud('Liked', icon: Icons.favorite_rounded);
                              },
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: _toggleControls,
                        onVerticalDragUpdate: _locked
                            ? null
                            : (d) => _onVolumeDrag(d.delta.dy),
                        onDoubleTap: _locked
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                widget.controller.seekRelative(
                                  const Duration(seconds: 10),
                                );
                                _showHud('+10s', icon: Icons.fast_forward_rounded);
                              },
                      ),
                    ),
                  ],
                ),

                // 3. Double-tap / Brightness / Volume HUD Indicator
                if (_seekIndicator != null)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_hudIcon != null) ...[
                            Icon(_hudIcon, color: Colors.white, size: 20),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            _seekIndicator!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // 4. Lock-only floating unlock button
                if (_locked && _controlsVisible)
                  Positioned(
                    top: 24,
                    left: 20,
                    child: SafeArea(
                      child: IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.65),
                        ),
                        tooltip: 'Unlock controls',
                        onPressed: () {
                          setState(() {
                            _locked = false;
                            _controlsVisible = true;
                          });
                          _scheduleAutoHide();
                        },
                        icon: Icon(Icons.lock_rounded, color: accent),
                      ),
                    ),
                  ),

                // 5. Full MX-Player Controls Overlay
                if (!_locked && _controlsVisible)
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.72),
                          Colors.transparent,
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.82),
                        ],
                        stops: const [0.0, 0.25, 0.72, 1.0],
                      ),
                    ),
                    child: SafeArea(
                      child: Column(
                        children: [
                          // Top Bar
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  tooltip: 'Exit Fullscreen',
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: const Icon(
                                    Icons.arrow_back_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                // Manual Portrait / Landscape Rotate button
                                TextButton.icon(
                                  onPressed: _toggleOrientation,
                                  icon: const Icon(
                                    Icons.screen_rotation_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  label: Text(
                                    _isLandscape ? 'Landscape' : 'Portrait',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                // Aspect Fit button
                                TextButton(
                                  onPressed: _cycleFit,
                                  child: Text(
                                    _fitLabel,
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                // Playback Speed
                                PopupMenuButton<double>(
                                  color: const Color(0xFF242424),
                                  onSelected: (s) {
                                    widget.controller.setPlaybackSpeed(s);
                                    _scheduleAutoHide();
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 0.5,
                                      child: Text('0.5x', style: TextStyle(color: Colors.white)),
                                    ),
                                    PopupMenuItem(
                                      value: 1.0,
                                      child: Text('1.0x', style: TextStyle(color: Colors.white)),
                                    ),
                                    PopupMenuItem(
                                      value: 1.25,
                                      child: Text('1.25x', style: TextStyle(color: Colors.white)),
                                    ),
                                    PopupMenuItem(
                                      value: 1.5,
                                      child: Text('1.5x', style: TextStyle(color: Colors.white)),
                                    ),
                                    PopupMenuItem(
                                      value: 2.0,
                                      child: Text('2.0x', style: TextStyle(color: Colors.white)),
                                    ),
                                  ],
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 6,
                                    ),
                                    child: Text(
                                      '${widget.controller.playbackSpeed}x',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ),
                                // Lock screen button
                                IconButton(
                                  tooltip: 'Lock Controls',
                                  onPressed: () =>
                                      setState(() => _locked = true),
                                  icon: const Icon(
                                    Icons.lock_open_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const Spacer(),

                          // Center Playback Controls
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                onPressed: widget.controller.previous,
                                icon: const Icon(
                                  Icons.skip_previous_rounded,
                                  color: Colors.white,
                                  size: 34,
                                ),
                              ),
                              const SizedBox(width: 12),
                              IconButton(
                                onPressed: () {
                                  widget.controller.seekRelative(
                                    const Duration(seconds: -10),
                                  );
                                  _scheduleAutoHide();
                                },
                                icon: const Icon(
                                  Icons.fast_rewind_rounded,
                                  color: Colors.white,
                                  size: 36,
                                ),
                              ),
                              const SizedBox(width: 18),
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.92),
                                ),
                                child: IconButton(
                                  onPressed: () {
                                    widget.controller.togglePlayPause();
                                    _scheduleAutoHide();
                                  },
                                  icon: Icon(
                                    widget.controller.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    color: Colors.black,
                                    size: 38,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 18),
                              IconButton(
                                onPressed: () {
                                  widget.controller.seekRelative(
                                    const Duration(seconds: 10),
                                  );
                                  _scheduleAutoHide();
                                },
                                icon: const Icon(
                                  Icons.fast_forward_rounded,
                                  color: Colors.white,
                                  size: 36,
                                ),
                              ),
                              const SizedBox(width: 12),
                              IconButton(
                                onPressed: widget.controller.next,
                                icon: const Icon(
                                  Icons.skip_next_rounded,
                                  color: Colors.white,
                                  size: 34,
                                ),
                              ),
                            ],
                          ),

                          const Spacer(),

                          // Bottom Seekbar + Volume + Actions
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ValueListenableBuilder<Duration>(
                                  valueListenable:
                                      widget.controller.positionNotifier,
                                  builder: (_, pos, _) {
                                    final maxMs =
                                        durMs > 0 ? durMs.toDouble() : 1.0;
                                    final valMs = (_scrubMs ??
                                            pos.inMilliseconds.toDouble())
                                        .clamp(0.0, maxMs);
                                    final displayPos = Duration(
                                      milliseconds: valMs.round(),
                                    );
                                    final rem =
                                        widget.controller.duration - displayPos;

                                    return Column(
                                      children: [
                                        SliderTheme(
                                          data: SliderTheme.of(context).copyWith(
                                            trackHeight: 3,
                                            thumbShape:
                                                const RoundSliderThumbShape(
                                              enabledThumbRadius: 6,
                                            ),
                                            overlayShape:
                                                const RoundSliderOverlayShape(
                                              overlayRadius: 12,
                                            ),
                                            activeTrackColor: Colors.white,
                                            inactiveTrackColor: Colors.white
                                                .withValues(alpha: 0.28),
                                            thumbColor: Colors.white,
                                          ),
                                          child: Slider(
                                            value: valMs,
                                            min: 0,
                                            max: maxMs,
                                            onChanged: durMs > 0
                                                ? (v) => setState(
                                                    () => _scrubMs = v)
                                                : null,
                                            onChangeEnd: durMs > 0
                                                ? (v) async {
                                                    await widget.controller.seek(
                                                      Duration(
                                                        milliseconds: v.round(),
                                                      ),
                                                    );
                                                    if (mounted) {
                                                      setState(
                                                        () => _scrubMs = null,
                                                      );
                                                    }
                                                    _scheduleAutoHide();
                                                  }
                                                : null,
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                _fmt(displayPos),
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 12,
                                                ),
                                              ),
                                              Text(
                                                durMs > 0
                                                    ? '-${_fmt(rem)}'
                                                    : '0:00',
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    TextButton.icon(
                                      onPressed: _triggerAudioControl,
                                      icon: const Icon(
                                        Icons.volume_up_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                      label: const Text(
                                        'Audio',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    ValueListenableBuilder<Set<String>>(
                                      valueListenable:
                                          widget.likedPathsNotifier,
                                      builder: (_, liked, _) {
                                        final isLiked =
                                            liked.contains(item.path);
                                        return IconButton(
                                          onPressed: () =>
                                              widget.onToggleLike(item),
                                          icon: Icon(
                                            isLiked
                                                ? Icons.favorite_rounded
                                                : Icons.favorite_border_rounded,
                                            color: isLiked
                                                ? accent
                                                : Colors.white,
                                            size: 21,
                                          ),
                                        );
                                      },
                                    ),
                                    IconButton(
                                      tooltip: 'Loop',
                                      onPressed:
                                          widget.controller.cycleRepeatMode,
                                      icon: Icon(
                                        widget.controller.repeatMode ==
                                                MeloRepeatMode.one
                                            ? Icons.repeat_one_rounded
                                            : Icons.repeat_rounded,
                                        color: widget.controller.repeatMode !=
                                                MeloRepeatMode.off
                                            ? accent
                                            : Colors.white70,
                                        size: 21,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Exit Fullscreen',
                                      onPressed: () =>
                                          Navigator.of(context).pop(),
                                      icon: const Icon(
                                        Icons.fullscreen_exit_rounded,
                                        color: Colors.white,
                                        size: 24,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildVideoSurface(
    MediaItem item,
    bool showMobileVideo,
    VideoPlayerController? vc,
    bool isGif,
  ) {
    if (!Platform.isLinux && isGif) {
      return Image.file(
        File(item.path),
        fit: _videoFit,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
      );
    }
    if (showMobileVideo && vc != null) {
      if (_videoFit == BoxFit.fill) {
        return SizedBox.expand(child: VideoPlayer(vc));
      }
      return FittedBox(
        fit: _videoFit,
        child: SizedBox(
          width: vc.value.size.width > 0 ? vc.value.size.width : 1280,
          height: vc.value.size.height > 0 ? vc.value.size.height : 720,
          child: VideoPlayer(vc),
        ),
      );
    }
    return ValueListenableBuilder<Uint8List?>(
      valueListenable: widget.controller.currentVideoFrame,
      builder: (_, frame, _) {
        if (frame != null) {
          return Image.memory(
            frame,
            fit: _videoFit,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
          );
        }
        return const CircularProgressIndicator(color: Colors.white);
      },
    );
  }
}
