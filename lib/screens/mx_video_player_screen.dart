import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../models/media_item.dart';
import '../services/artwork_service.dart';
import '../services/device_audio_detector.dart';
import '../services/playback_controller.dart';
import '../services/theme_accent.dart';
import '../services/video_track_service.dart';
import '../widgets/equalizer_sheet.dart';
import '../widgets/media_artwork.dart';
import 'fullscreen_video_player.dart';

/// Dedicated MX-style Video Player screen, completely separated from the Music Player.
class MxVideoPlayerScreen extends StatefulWidget {
  const MxVideoPlayerScreen({
    super.key,
    required this.controller,
    required this.likedPathsNotifier,
    required this.onToggleLike,
    required this.onAddToPlaylist,
    required this.onRemoveFromImported,
    this.importedPathsNotifier,
    this.onImportItem,
  });

  final PlaybackController controller;
  final ValueListenable<Set<String>> likedPathsNotifier;
  final void Function(MediaItem item) onToggleLike;
  final void Function(MediaItem item) onAddToPlaylist;
  final Future<void> Function(MediaItem item) onRemoveFromImported;
  final ValueListenable<Set<String>>? importedPathsNotifier;
  final Future<void> Function(MediaItem item)? onImportItem;

  @override
  State<MxVideoPlayerScreen> createState() => _MxVideoPlayerScreenState();
}

class _MxVideoPlayerScreenState extends State<MxVideoPlayerScreen> {
  static const MethodChannel _systemUiChannel =
      MethodChannel('com.example.melo/system_ui');

  DeviceAudioStatus? _deviceStatus;
  Color _glowColor = const Color(0xFF1DB954);
  String? _glowPath;
  double _dragOffset = 0;
  double? _scrubMs;
  bool _showLikeBurst = false;
  int _likeBurstSeq = 0;
  double _zoomScale = 1.0;
  String _aspectMode = 'Fit';
  double _brightness = 1.0;
  bool _captionsEnabled = true;
  String? _tracksPath;
  VideoTracksResult? _tracksResult;

  void _syncTracks(MediaItem item) {
    if (_tracksPath == item.path) return;
    _tracksPath = item.path;
    _tracksResult = null;
    VideoTrackService.instance.inspectVideo(item.path).then((res) {
      if (mounted && _tracksPath == item.path) {
        setState(() => _tracksResult = res);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    DeviceAudioDetector.instance.detectStatus(context).then((s) {
      if (mounted) setState(() => _deviceStatus = s);
    });
  }

  void _syncGlowColor(MediaItem item) {
    if (_glowPath == item.path) return;
    _glowPath = item.path;
    _glowColor = ArtworkService.instance.getFallbackColor(item.path);
    ArtworkService.instance.getDominantColor(item).then((c) {
      if (mounted && _glowPath == item.path) {
        setState(() => _glowColor = c);
      }
    });
  }

  void _triggerDoubleTapLike(MediaItem item) {
    HapticFeedback.lightImpact();
    if (!widget.likedPathsNotifier.value.contains(item.path)) {
      widget.onToggleLike(item);
    }
    final seq = ++_likeBurstSeq;
    setState(() => _showLikeBurst = true);
    Future<void>.delayed(const Duration(milliseconds: 760), () {
      if (mounted && _likeBurstSeq == seq) {
        setState(() => _showLikeBurst = false);
      }
    });
  }

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FullscreenVideoPlayer(
          controller: widget.controller,
          likedPathsNotifier: widget.likedPathsNotifier,
          onToggleLike: widget.onToggleLike,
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

  Future<void> _enterPip() async {
    if (!Platform.isAndroid) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Picture-in-Picture is supported on Android 8.0+'),
          ),
        );
      }
      return;
    }
    try {
      await _systemUiChannel.invokeMethod('enterPip');
    } catch (_) {}
  }

  void _openAudioTracksSheet(MediaItem item) {
    _syncTracks(item);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF181818),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Audio & Caption Tracker',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              if (_tracksResult == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF222222),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _tracksResult!.hasAudio
                            ? Icons.audiotrack_rounded
                            : Icons.volume_off_rounded,
                        color: _tracksResult!.hasAudio
                            ? const Color(0xFF1DB954)
                            : Colors.orangeAccent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _tracksResult!.hasAudio
                              ? 'Audio available (${_tracksResult!.audioTracks.length} track${_tracksResult!.audioTracks.length == 1 ? '' : 's'})'
                              : 'No audio track detected in this video',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                ..._tracksResult!.audioTracks.map((t) {
                  final selected =
                      widget.controller.selectedAudioStream == t.index ||
                      (widget.controller.selectedAudioStream == null &&
                          t == _tracksResult!.audioTracks.first);
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: selected
                          ? meloAccentNotifier.value
                          : const Color(0xFF8E8E8E),
                    ),
                    title: Text(
                      t.language,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Track #${t.index} • ${t.mime}',
                      style: const TextStyle(
                        color: Color(0xFF9E9E9E),
                        fontSize: 12,
                      ),
                    ),
                    onTap: () {
                      widget.controller.setAudioStreamIndex(t.index);
                      Navigator.of(ctx).pop();
                    },
                  );
                }),
                const SizedBox(height: 8),
                Text(
                  _tracksResult!.hasCaptions
                      ? 'Captions detected (${_tracksResult!.sidecarCaptions.isNotEmpty ? 'SRT/VTT loaded' : '${_tracksResult!.subtitleTracks.length} embedded'})'
                      : 'No captions (.srt/.vtt or subtitle stream) found',
                  style: const TextStyle(
                    color: Color(0xFFBDBDBD),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _openDisplaySettingsSheet() {
    final accent = meloAccentNotifier.value;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF181818),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Display Settings',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.brightness_6_rounded,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    const Text(
                      'Brightness',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${(_brightness * 100).round()}%',
                      style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                Slider(
                  value: _brightness,
                  min: 0.25,
                  max: 1.0,
                  activeColor: accent,
                  onChanged: (v) {
                    setState(() => _brightness = v);
                    setModalState(() {});
                    if (Platform.isAndroid) {
                      _systemUiChannel.invokeMethod('setBrightness', {'level': v});
                    }
                  },
                ),
                const SizedBox(height: 6),
                const Text(
                  'Aspect Ratio',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['Fit', 'Fill', '16:9', '4:3'].map((mode) {
                    final selected = _aspectMode == mode;
                    return ChoiceChip(
                      label: Text(mode),
                      selected: selected,
                      selectedColor: accent,
                      backgroundColor: const Color(0xFF242424),
                      labelStyle: TextStyle(
                        color: selected ? Colors.black : Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) {
                        setState(() => _aspectMode = mode);
                        setModalState(() {});
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text(
                      'Zoom',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () {
                        setState(() => _zoomScale = (_zoomScale - 0.25).clamp(1.0, 2.5));
                        setModalState(() {});
                      },
                      icon: const Icon(Icons.zoom_out_rounded, color: Colors.white),
                    ),
                    Text(
                      '${_zoomScale.toStringAsFixed(2)}x',
                      style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                    ),
                    IconButton(
                      onPressed: () {
                        setState(() => _zoomScale = (_zoomScale + 0.25).clamp(1.0, 2.5));
                        setModalState(() {});
                      },
                      icon: const Icon(Icons.zoom_in_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _toggleAudioOnly(MediaItem item) {
    final nextAudioOnly = !widget.controller.isAudioOnlyVideo;
    widget.controller.playItem(
      item,
      queue: widget.controller.queue,
      previewOnly: widget.controller.isPreviewOnly,
      audioOnly: nextAudioOnly,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextAudioOnly
              ? 'Background audio mode enabled (saves battery)'
              : 'Video mode restored',
        ),
      ),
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (_, _) => Row(
              children: [
                const Icon(
                  Icons.volume_down_rounded,
                  color: Color(0xFFBDBDBD),
                ),
                Expanded(
                  child: Slider(
                    value: widget.controller.volume,
                    activeColor: Colors.white,
                    onChanged: widget.controller.setVolume,
                  ),
                ),
                const Icon(
                  Icons.volume_up_rounded,
                  color: Color(0xFFBDBDBD),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openMoreMenu(MediaItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.fullscreen_rounded, color: Colors.white),
              title: const Text(
                'Fullscreen Mode',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _openFullscreen();
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded, color: Colors.white),
              title: const Text(
                'Add to playlist',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                widget.onAddToPlaylist(item);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: Color(0xFFE57373),
              ),
              title: const Text(
                'Remove from Home',
                style: TextStyle(color: Color(0xFFE57373)),
              ),
              onTap: () async {
                Navigator.of(ctx).pop();
                await widget.onRemoveFromImported(item);
                if (mounted) Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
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
            return Scaffold(
              backgroundColor: const Color(0xFF121212),
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(
                    'Close',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            );
          }

          _syncGlowColor(item);
        _syncTracks(item);
          final durMs = widget.controller.duration.inMilliseconds;
          final vc = widget.controller.mobileVideoController;
          final showMobileVideo = (Platform.isAndroid || Platform.isIOS) &&
              vc != null &&
              vc.value.isInitialized &&
              item.extension.toLowerCase() != 'gif';

          return GestureDetector(
            onVerticalDragUpdate: (d) {
              if (d.delta.dy > 0 || _dragOffset > 0) {
                setState(() {
                  _dragOffset = (_dragOffset + d.delta.dy).clamp(0.0, 400.0);
                });
              }
            },
            onVerticalDragEnd: (d) {
              final vy = d.primaryVelocity ?? 0;
              if (_dragOffset > 110 || vy > 500) {
                Navigator.of(context).pop();
              } else {
                setState(() => _dragOffset = 0);
              }
            },
            child: AnimatedContainer(
              duration: _dragOffset == 0
                  ? const Duration(milliseconds: 200)
                  : Duration.zero,
              transform: Matrix4.translationValues(0, _dragOffset, 0),
              child: ValueListenableBuilder<bool>(
                valueListenable: meloOledBlackNotifier,
                builder: (context, oled, child) {
                  return Scaffold(
                    backgroundColor: oled ? Colors.black : const Color(0xFF121212),
                    body: Container(
                      decoration: oled
                          ? const BoxDecoration(color: Colors.black)
                          : BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color.lerp(
                                    const Color(0xFF181818),
                                    _glowColor,
                                    0.35,
                                  )!,
                                  const Color(0xFF121212),
                                  const Color(0xFF0A0A0A),
                                ],
                              ),
                            ),
                      child: child,
                    ),
                  );
                },
                child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      child: Column(
                        children: [
                          // Top Header
                          Row(
                            children: [
                              IconButton(
                                onPressed: () => Navigator.of(context).pop(),
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: Colors.white,
                                  size: 32,
                                ),
                              ),
                              const Expanded(
                                child: Text(
                                  'MX VIDEO PLAYER',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Color(0xFFBDBDBD),
                                    fontSize: 12,
                                    letterSpacing: 1.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (Platform.isAndroid)
                                IconButton(
                                  tooltip: 'Picture-in-Picture',
                                  onPressed: _enterPip,
                                  icon: const Icon(
                                    Icons.picture_in_picture_alt_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              if (widget.importedPathsNotifier != null &&
                                  widget.onImportItem != null)
                                ValueListenableBuilder<Set<String>>(
                                  valueListenable:
                                      widget.importedPathsNotifier!,
                                  builder: (_, imported, _) {
                                    if (imported.contains(item.path)) {
                                      return const SizedBox.shrink();
                                    }
                                    return TextButton.icon(
                                      onPressed: () async {
                                        await widget.onImportItem!(item);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Imported "${item.title}" to Home',
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.download_rounded,
                                        size: 18,
                                        color: Color(0xFF1DB954),
                                      ),
                                      label: const Text(
                                        'Import',
                                        style: TextStyle(
                                          color: Color(0xFF1DB954),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              IconButton(
                                tooltip: 'More',
                                onPressed: () => _openMoreMenu(item),
                                icon: const Icon(
                                  Icons.more_vert_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),

                          const Spacer(),

                          // Video Surface
                          _buildVideoStage(item, showMobileVideo, vc),

                          const Spacer(),

                          // Title + Artist + Output Device + Like
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            item.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFFBDBDBD),
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ),
                                        if (_deviceStatus != null) ...[
                                          const SizedBox(width: 8),
                                          Icon(
                                            _deviceStatus!.audioIcon,
                                            size: 16,
                                            color: accent,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              ValueListenableBuilder<Set<String>>(
                                valueListenable: widget.likedPathsNotifier,
                                builder: (_, liked, _) {
                                  final isLiked = liked.contains(item.path);
                                  return IconButton(
                                    onPressed: () => widget.onToggleLike(item),
                                    icon: Icon(
                                      isLiked
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      color: isLiked ? accent : Colors.white,
                                      size: 26,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),

                          const SizedBox(height: 8),

                          // Sleek Video Seekbar (elapsed on left, remaining on right)
                          ValueListenableBuilder<Duration>(
                            valueListenable: widget.controller.positionNotifier,
                            builder: (_, pos, _) {
                              final maxMs =
                                  durMs > 0 ? durMs.toDouble() : 1.0;
                              final valMs =
                                  (_scrubMs ?? pos.inMilliseconds.toDouble())
                                      .clamp(0.0, maxMs);
                              final displayPos =
                                  Duration(milliseconds: valMs.round());
                              final rem =
                                  widget.controller.duration - displayPos;

                              return Column(
                                children: [
                                  SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 3,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 6,
                                      ),
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                        overlayRadius: 12,
                                      ),
                                      activeTrackColor: Colors.white,
                                      inactiveTrackColor:
                                          Colors.white.withValues(alpha: 0.24),
                                      thumbColor: Colors.white,
                                    ),
                                    child: Slider(
                                      value: valMs,
                                      min: 0,
                                      max: maxMs,
                                      onChanged: durMs > 0
                                          ? (v) => setState(() => _scrubMs = v)
                                          : null,
                                      onChangeEnd: durMs > 0
                                          ? (v) async {
                                              await widget.controller.seek(
                                                Duration(
                                                  milliseconds: v.round(),
                                                ),
                                              );
                                              if (mounted) {
                                                setState(() => _scrubMs = null);
                                              }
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
                                            color: Color(0xFF9E9E9E),
                                            fontSize: 12,
                                          ),
                                        ),
                                        Text(
                                          durMs > 0
                                              ? '-${_fmt(rem)}'
                                              : '0:00',
                                          style: const TextStyle(
                                            color: Color(0xFF9E9E9E),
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

                          const SizedBox(height: 10),

                          // Clean Video Playback Controls (Rewind, Play/Pause, Forward)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              IconButton(
                                tooltip: 'Previous',
                                onPressed: widget.controller.previous,
                                icon: const Icon(
                                  Icons.skip_previous_rounded,
                                  color: Color(0xFFBDBDBD),
                                  size: 30,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Rewind 10s',
                                onPressed: () => widget.controller.seekRelative(
                                  const Duration(seconds: -10),
                                ),
                                icon: const Icon(
                                  Icons.fast_rewind_rounded,
                                  color: Colors.white,
                                  size: 38,
                                ),
                              ),
                              Container(
                                width: 64,
                                height: 64,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                ),
                                child: IconButton(
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    widget.controller.togglePlayPause();
                                  },
                                  icon: Icon(
                                    widget.controller.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    color: const Color(0xFF121212),
                                    size: 38,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Forward 10s',
                                onPressed: () => widget.controller.seekRelative(
                                  const Duration(seconds: 10),
                                ),
                                icon: const Icon(
                                  Icons.fast_forward_rounded,
                                  color: Colors.white,
                                  size: 38,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Next',
                                onPressed: widget.controller.next,
                                icon: const Icon(
                                  Icons.skip_next_rounded,
                                  color: Color(0xFFBDBDBD),
                                  size: 30,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 12),

                          // Bottom Video Utility Row (Audio, Speed, Loop, A-B Loop, Audio-Only, Fullscreen)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                              TextButton.icon(
                                onPressed: _triggerAudioControl,
                                icon: const Icon(
                                  Icons.volume_up_rounded,
                                  size: 19,
                                  color: Colors.white,
                                ),
                                label: const Text(
                                  'Audio',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              PopupMenuButton<double>(
                                color: const Color(0xFF282828),
                                onSelected: widget.controller.setPlaybackSpeed,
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
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF262626),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${widget.controller.playbackSpeed}x',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: widget.controller.cycleRepeatMode,
                                icon: Icon(
                                  widget.controller.repeatMode ==
                                          MeloRepeatMode.one
                                      ? Icons.repeat_one_rounded
                                      : Icons.repeat_rounded,
                                  size: 18,
                                  color: widget.controller.repeatMode !=
                                          MeloRepeatMode.off
                                      ? accent
                                      : const Color(0xFFBDBDBD),
                                ),
                                label: Text(
                                  'Loop',
                                  style: TextStyle(
                                    color: widget.controller.repeatMode !=
                                            MeloRepeatMode.off
                                        ? accent
                                        : const Color(0xFFBDBDBD),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: widget.controller.isAudioOnlyVideo
                                    ? 'Switch to Video'
                                    : 'Play as Audio (saves battery)',
                                onPressed: () => _toggleAudioOnly(item),
                                icon: Icon(
                                  Icons.headphones_rounded,
                                  size: 20,
                                  color: widget.controller.isAudioOnlyVideo
                                      ? accent
                                      : Colors.white,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  if (widget.controller.loopA == null) {
                                    widget.controller.setLoopA();
                                  } else if (widget.controller.loopB == null) {
                                    widget.controller.setLoopB();
                                  } else {
                                    widget.controller.clearABLoop();
                                  }
                                },
                                icon: Icon(
                                  Icons.repeat_on_outlined,
                                  size: 18,
                                  color: widget.controller.loopA != null
                                      ? accent
                                      : const Color(0xFFBDBDBD),
                                ),
                                label: Text(
                                  widget.controller.loopA == null
                                      ? 'A-B'
                                      : widget.controller.loopB == null
                                          ? 'A→B'
                                          : 'A-B ✓',
                                  style: TextStyle(
                                    color: widget.controller.loopA != null
                                        ? accent
                                        : const Color(0xFFBDBDBD),
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => showMeloEqualizerSheet(
                                  context,
                                  widget.controller,
                                ),
                                icon: Icon(
                                  Icons.equalizer_rounded,
                                  size: 18,
                                  color: widget.controller.eqPreset != 'Flat' ||
                                          widget.controller.bassStrength > 0 ||
                                          widget.controller.reverbPreset != 'None'
                                      ? accent
                                      : const Color(0xFFBDBDBD),
                                ),
                                label: Text(
                                  'EQ',
                                  style: TextStyle(
                                    color: widget.controller.eqPreset != 'Flat' ||
                                            widget.controller.bassStrength > 0 ||
                                            widget.controller.reverbPreset != 'None'
                                        ? accent
                                        : const Color(0xFFBDBDBD),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Zoom Out',
                                onPressed: () => setState(() {
                                  _zoomScale =
                                      (_zoomScale - 0.25).clamp(1.0, 2.5);
                                }),
                                icon: const Icon(
                                  Icons.zoom_out_rounded,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Zoom In',
                                onPressed: () => setState(() {
                                  _zoomScale =
                                      (_zoomScale + 0.25).clamp(1.0, 2.5);
                                }),
                                icon: const Icon(
                                  Icons.zoom_in_rounded,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => _openAudioTracksSheet(item),
                                icon: Icon(
                                  _tracksResult?.hasAudio == false
                                      ? Icons.volume_off_rounded
                                      : Icons.audiotrack_rounded,
                                  size: 18,
                                  color: _tracksResult?.hasAudio == false
                                      ? Colors.orangeAccent
                                      : const Color(0xFFBDBDBD),
                                ),
                                label: const Text(
                                  'Tracks',
                                  style: TextStyle(color: Color(0xFFBDBDBD)),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => setState(
                                  () => _captionsEnabled = !_captionsEnabled,
                                ),
                                icon: Icon(
                                  Icons.closed_caption_rounded,
                                  size: 18,
                                  color: _captionsEnabled
                                      ? accent
                                      : const Color(0xFFBDBDBD),
                                ),
                                label: Text(
                                  'CC',
                                  style: TextStyle(
                                    color: _captionsEnabled
                                        ? accent
                                        : const Color(0xFFBDBDBD),
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _openDisplaySettingsSheet,
                                icon: const Icon(
                                  Icons.tune_rounded,
                                  size: 18,
                                  color: Color(0xFFBDBDBD),
                                ),
                                label: const Text(
                                  'Display',
                                  style: TextStyle(color: Color(0xFFBDBDBD)),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => _toggleAudioOnly(item),
                                icon: Icon(
                                  Icons.headphones_rounded,
                                  size: 18,
                                  color: widget.controller.isAudioOnlyVideo
                                      ? accent
                                      : const Color(0xFFBDBDBD),
                                ),
                                label: Text(
                                  'Bg Play',
                                  style: TextStyle(
                                    color: widget.controller.isAudioOnlyVideo
                                        ? accent
                                        : const Color(0xFFBDBDBD),
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _enterPip,
                                icon: const Icon(
                                  Icons.picture_in_picture_alt_rounded,
                                  size: 18,
                                  color: Color(0xFFBDBDBD),
                                ),
                                label: const Text(
                                  'PiP',
                                  style: TextStyle(color: Color(0xFFBDBDBD)),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _openFullscreen,
                                icon: const Icon(
                                  Icons.fullscreen_rounded,
                                  size: 20,
                                  color: Colors.white,
                                ),
                                label: const Text(
                                  'Fullscreen',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
        },
      ),
    );
  }

  Widget _buildVideoStage(
    MediaItem item,
    bool showMobileVideo,
    VideoPlayerController? mobileVc,
  ) {
    Widget content;
    final fitMode = _aspectMode == 'Fill' ? BoxFit.cover : BoxFit.contain;
    double targetRatio(double natural) {
      switch (_aspectMode) {
        case '16:9':
          return 16 / 9;
        case '4:3':
          return 4 / 3;
        default:
          return natural > 0 ? natural : 16 / 9;
      }
    }

    if (!Platform.isLinux && item.extension.toLowerCase() == 'gif') {
      content = Image.file(
        File(item.path),
        fit: fitMode,
        gaplessPlayback: true,
      );
    } else if (showMobileVideo && mobileVc != null) {
      final ratio = targetRatio(mobileVc.value.aspectRatio);
      content = AspectRatio(
        aspectRatio: ratio,
        child: VideoPlayer(mobileVc),
      );
    } else {
      content = AspectRatio(
        aspectRatio: targetRatio(16 / 9),
        child: ValueListenableBuilder<Uint8List?>(
          valueListenable: widget.controller.currentVideoFrame,
          builder: (_, frame, _) {
            if (frame != null) {
              return Image.memory(
                frame,
                fit: fitMode,
                gaplessPlayback: true,
              );
            }
            return Center(
              child: MediaArtwork(item: item, size: 160, borderRadius: 12),
            );
          },
        ),
      );
    }

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 280),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF2E2E2E)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.scale(scale: _zoomScale, child: content),
          if (_brightness < 0.99)
            IgnorePointer(
              child: Container(
                color: Colors.black.withValues(alpha: (1.0 - _brightness) * 0.85),
              ),
            ),
          if (_captionsEnabled &&
              (_tracksResult?.sidecarCaptions.isNotEmpty ?? false))
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: ValueListenableBuilder<Duration>(
                valueListenable: widget.controller.positionNotifier,
                builder: (_, pos, _) {
                  final text = VideoTrackService.captionAt(
                    _tracksResult!.sidecarCaptions,
                    pos,
                  );
                  if (text == null) return const SizedBox.shrink();
                  return Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        text,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          Positioned.fill(
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onDoubleTap: () {
                      HapticFeedback.selectionClick();
                      widget.controller.seekRelative(
                        const Duration(seconds: -10),
                      );
                    },
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onDoubleTap: () => _triggerDoubleTapLike(item),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onDoubleTap: () {
                      HapticFeedback.selectionClick();
                      widget.controller.seekRelative(
                        const Duration(seconds: 10),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          if (_showLikeBurst)
            IgnorePointer(
              child: Icon(
                Icons.favorite_rounded,
                key: ValueKey(_likeBurstSeq),
                color: const Color(0xFFFF3B5C),
                size: 80,
              ),
            ),
          Positioned(
            right: 8,
            bottom: 8,
            child: Material(
              color: Colors.black.withValues(alpha: 0.62),
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap: _openFullscreen,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(
                    Icons.fullscreen_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
