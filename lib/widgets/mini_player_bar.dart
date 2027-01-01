import 'package:flutter/material.dart';
import '../models/media_item.dart';
import '../services/artwork_service.dart';
import '../services/device_audio_detector.dart';
import '../services/playback_controller.dart';
import '../services/theme_accent.dart';
import 'media_artwork.dart';

/// Docked Spotify-style mini player bar with Play/Pause, Like, Device/Audio badges, and Stop/Close.
class MiniPlayerBar extends StatefulWidget {
  const MiniPlayerBar({
    super.key,
    required this.controller,
    required this.likedPaths,
    required this.onToggleLike,
    required this.onTapOpen,
  });

  final PlaybackController controller;
  final Set<String> likedPaths;
  final void Function(MediaItem item) onToggleLike;
  final VoidCallback onTapOpen;

  @override
  State<MiniPlayerBar> createState() => _MiniPlayerBarState();
}

class _MiniPlayerBarState extends State<MiniPlayerBar> {
  DeviceAudioStatus? _status;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    DeviceAudioDetector.instance.detectStatus(context).then((s) {
      if (mounted) setState(() => _status = s);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: meloAccentNotifier,
      builder: (context, accent, _) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
        final item = widget.controller.currentItem;
        if (item == null) return const SizedBox.shrink();

        final isLiked = widget.likedPaths.contains(item.path);
        final durMs = widget.controller.duration.inMilliseconds;
        final tint = ArtworkService.instance.getCachedColorSync(item.path) ??
            ArtworkService.instance.getFallbackColor(item.path);

        return TweenAnimationBuilder<double>(
          key: ValueKey(item.path),
          tween: Tween(begin: 0.93, end: 1.0),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutBack,
          builder: (_, scale, child) => Transform.scale(
            scale: scale,
            child: child,
          ),
          child: GestureDetector(
            onTap: widget.onTapOpen,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              decoration: BoxDecoration(
                color: Color.lerp(const Color(0xFF1E1E1E), tint, 0.25),
                borderRadius: BorderRadius.circular(10),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        MediaArtwork(item: item, size: 42, borderRadius: 6),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      item.isVideo
                                          ? 'Video • ${item.artist}'
                                          : item.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFFBDBDBD),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  if (_status != null) ...[
                                    const SizedBox(width: 6),
                                    Icon(
                                      _status!.deviceIcon,
                                      size: 13,
                                      color: accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      _status!.audioIcon,
                                      size: 13,
                                      color: accent,
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => widget.onToggleLike(item),
                          icon: Icon(
                            isLiked ? Icons.favorite : Icons.favorite_border,
                            color: isLiked ? accent : Colors.white,
                            size: 20,
                          ),
                        ),
                        IconButton(
                          onPressed: widget.controller.togglePlayPause,
                          icon: Icon(
                            widget.controller.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Stop & Close',
                          onPressed: widget.controller.stop,
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Color(0xFFBDBDBD),
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ValueListenableBuilder<Duration>(
                    valueListenable: widget.controller.positionNotifier,
                    builder: (context, pos, _) {
                      final progress = durMs > 0
                          ? (pos.inMilliseconds / durMs).clamp(0.0, 1.0)
                          : 0.0;
                      return LinearProgressIndicator(
                        value: progress,
                        minHeight: 2.5,
                        backgroundColor: Colors.white.withValues(alpha: 0.14),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Colors.white,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
      ),
    );
  }
}
