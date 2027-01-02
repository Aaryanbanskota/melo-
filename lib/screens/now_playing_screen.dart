import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/media_item.dart';
import '../services/artwork_service.dart';
import '../services/device_audio_detector.dart';
import '../services/local_account_storage.dart';
import '../services/lyrics_service.dart';
import '../services/playback_controller.dart';
import '../services/theme_accent.dart';
import '../widgets/equalizer_sheet.dart';
import '../widgets/media_artwork.dart';

/// Full-screen Music Player view with Dynamic Album Glow, Peek-Swipe Carousel,
/// Sleep Timer, Playback Speed, Lyrics, and Up Next Queue.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({
    super.key,
    required this.controller,
    required this.storage,
    required this.likedPathsNotifier,
    required this.onToggleLike,
    required this.onAddToPlaylist,
    required this.onRemoveFromImported,
    this.importedPathsNotifier,
    this.onImportItem,
    this.onEditTags,
  });

  final PlaybackController controller;
  final LocalAccountStorage storage;
  final ValueListenable<Set<String>> likedPathsNotifier;
  final void Function(MediaItem item) onToggleLike;
  final void Function(MediaItem item) onAddToPlaylist;
  final Future<void> Function(MediaItem item) onRemoveFromImported;
  final ValueListenable<Set<String>>? importedPathsNotifier;
  final Future<void> Function(MediaItem item)? onImportItem;
  final Future<void> Function(MediaItem item)? onEditTags;

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  DeviceAudioStatus? _deviceStatus;
  double _dragOffset = 0;
  bool _showLikeBurst = false;
  int _likeBurstSeq = 0;
  PageController? _coverPageController;
  int _lastSyncedIndex = -1;
  Color _glowColor = const Color(0xFF1DB954);
  String? _glowPath;
  bool _endNoticeShown = false;
  bool _isScrubbing = false;
  double _scrubMs = 0;

  @override
  void initState() {
    super.initState();
    _refreshGlowColor();
    widget.controller.addListener(_refreshGlowColor);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refreshGlowColor);
    _coverPageController?.dispose();
    super.dispose();
  }

  void _refreshGlowColor() {
    final item = widget.controller.currentItem;
    if (item == null || item.path == _glowPath) return;
    _glowPath = item.path;
    final cached = ArtworkService.instance.getCachedColorSync(item.path);
    if (cached != null) {
      if (mounted) setState(() => _glowColor = cached);
      return;
    }
    ArtworkService.instance.getDominantColor(item).then((c) {
      if (mounted && widget.controller.currentItem?.path == item.path) {
        setState(() => _glowColor = c);
      }
    });
  }

  void _ensurePageController(List<MediaItem> queue, MediaItem current) {
    final idx = queue.indexWhere((e) => e.path == current.path);
    final targetIdx = idx < 0 ? 0 : idx;
    if (_coverPageController == null) {
      _lastSyncedIndex = targetIdx;
      _coverPageController = PageController(
        initialPage: targetIdx,
        viewportFraction: 0.92,
      );
    } else if (_lastSyncedIndex != targetIdx &&
        _coverPageController!.hasClients) {
      _lastSyncedIndex = targetIdx;
      _coverPageController!.jumpToPage(targetIdx);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refreshDeviceStatus();
  }

  Future<void> _refreshDeviceStatus() async {
    final status = await DeviceAudioDetector.instance.detectStatus(context);
    if (mounted) setState(() => _deviceStatus = status);
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _confirmRemove(MediaItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF242424),
        title: const Text(
          'Remove from Home?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Remove "${item.title}" from your imported Home media? (The file on your device will not be deleted.)',
          style: const TextStyle(color: Color(0xFFBDBDBD)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF9E9E9E)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE57373),
              foregroundColor: Colors.black,
            ),
            child: const Text(
              'Remove',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await widget.onRemoveFromImported(item);
      if (mounted) Navigator.of(context).pop();
    }
  }

  void _showNoMoreSongsBox() {
    if (_endNoticeShown || !mounted) return;
    _endNoticeShown = true;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF282828),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: Color(0xFF1DB954)),
              SizedBox(width: 10),
              Text(
                'No more songs in queue',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    Future<void>.delayed(const Duration(seconds: 2), () {
      _endNoticeShown = false;
    });
  }

  void _triggerDoubleTapLike(MediaItem item) {
    HapticFeedback.lightImpact();
    if (!widget.likedPathsNotifier.value.contains(item.path)) {
      widget.onToggleLike(item);
    }
    final seq = ++_likeBurstSeq;
    setState(() => _showLikeBurst = true);
    Future<void>.delayed(const Duration(milliseconds: 780), () {
      if (mounted && _likeBurstSeq == seq) {
        setState(() => _showLikeBurst = false);
      }
    });
  }

  void _openSleepTimerSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 260),
        reverseDuration: Duration(milliseconds: 200),
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Sleep Timer',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final opt in const [
              ('15 minutes', Duration(minutes: 15)),
              ('30 minutes', Duration(minutes: 30)),
              ('45 minutes', Duration(minutes: 45)),
              ('1 hour', Duration(hours: 1)),
            ])
              ListTile(
                leading: const Icon(Icons.bedtime_outlined, color: Colors.white),
                title: Text(opt.$1, style: const TextStyle(color: Colors.white)),
                onTap: () {
                  widget.controller.startSleepTimer(opt.$2);
                  Navigator.of(ctx).pop();
                },
              ),
            ListTile(
              leading: const Icon(Icons.music_off_rounded, color: Colors.white),
              title: const Text(
                'End of current track',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                widget.controller.enableEndOfTrackTimer();
                Navigator.of(ctx).pop();
              },
            ),
            ListTile(
              leading: const Icon(Icons.close_rounded, color: Color(0xFFE57373)),
              title: const Text(
                'Turn off timer',
                style: TextStyle(color: Color(0xFFE57373)),
              ),
              onTap: () {
                widget.controller.cancelSleepTimer();
                Navigator.of(ctx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLyricsSheet(MediaItem item) async {
    var lines = await LyricsService.instance.loadLyricsForTrack(
      item.path,
      widget.storage,
    );
    if (!mounted) return;

    Future<void> saveAndRefresh(
      String raw,
      void Function(void Function()) setModalState,
    ) async {
      await widget.storage.saveCustomLyrics(item.path, raw);
      final refreshed = await LyricsService.instance
          .loadLyricsForTrack(item.path, widget.storage);
      setModalState(() => lines = refreshed);
    }

    Future<void> importFromFile(
      BuildContext ctx,
      void Function(void Function()) setModalState,
    ) async {
      final raw = await LyricsService.instance.pickLyricsFile();
      if (raw == null || raw.trim().isEmpty) return;
      await saveAndRefresh(raw, setModalState);
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(content: Text('Lyrics imported and saved!')),
        );
      }
    }

    Future<void> pasteFromClipboard(
      BuildContext ctx,
      void Function(void Function()) setModalState,
    ) async {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text?.trim() ?? '';
      if (raw.isEmpty) {
        if (ctx.mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            const SnackBar(content: Text('Clipboard is empty')),
          );
        }
        return;
      }
      await saveAndRefresh(raw, setModalState);
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(content: Text('Lyrics pasted and saved!')),
        );
      }
    }

    Future<void> openManualEditor(
      BuildContext ctx,
      void Function(void Function()) setModalState,
    ) async {
      final existingRaw =
          await widget.storage.loadCustomLyrics(item.path) ??
              lines.map((e) => e.text).join('\n');
      if (!ctx.mounted) return;
      final ctrl = TextEditingController(text: existingRaw);
      final saved = await showDialog<String>(
        context: ctx,
        builder: (dCtx) => AlertDialog(
          backgroundColor: const Color(0xFF222222),
          title: const Text(
            'Edit / Paste Lyrics',
            style: TextStyle(color: Colors.white),
          ),
          content: TextField(
            controller: ctrl,
            maxLines: 8,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              hintText: 'Paste plain or [mm:ss] LRC lyrics...',
              hintStyle: TextStyle(color: Color(0xFF7A7A7A)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                if (data?.text != null) {
                  ctrl.text = data!.text!;
                }
              },
              child: const Text('Paste'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dCtx).pop(ctrl.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1DB954),
                foregroundColor: Colors.black,
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (saved != null) {
        await saveAndRefresh(saved, setModalState);
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF181818),
      isScrollControlled: true,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 300),
        reverseDuration: Duration(milliseconds: 220),
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.72,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lyrics • ${item.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => importFromFile(ctx, setModalState),
                        icon: const Icon(Icons.upload_file_rounded, size: 16),
                        label: const Text('Import'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => openManualEditor(ctx, setModalState),
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        label: const Text('Edit'),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF1DB954),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Color(0xFF2C2C2C)),
                Expanded(
                  child: lines.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.lyrics_rounded,
                                  color: Color(0xFF6E6E75),
                                  size: 44,
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'No lyrics yet for this track',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Import a .lrc or .txt file, paste copied lyrics, or type them manually.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Color(0xFF9E9E9E),
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                FilledButton.icon(
                                  onPressed: () =>
                                      importFromFile(ctx, setModalState),
                                  icon: const Icon(
                                    Icons.upload_file_rounded,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Import .lrc / .txt File',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF1DB954),
                                    foregroundColor: Colors.black,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => pasteFromClipboard(
                                        ctx,
                                        setModalState,
                                      ),
                                      icon: const Icon(
                                        Icons.content_paste_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Paste'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        side: const BorderSide(
                                          color: Color(0xFF42424A),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          openManualEditor(ctx, setModalState),
                                      icon: const Icon(
                                        Icons.edit_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Type'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        side: const BorderSide(
                                          color: Color(0xFF42424A),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        )
                      : ValueListenableBuilder<Duration>(
                          valueListenable: widget.controller.positionNotifier,
                          builder: (_, pos, _) {
                            int activeIdx = -1;
                            for (int i = 0; i < lines.length; i++) {
                              final ts = lines[i].timestamp;
                              if (ts != null && ts <= pos) {
                                activeIdx = i;
                              }
                            }
                            return ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              itemCount: lines.length,
                              itemBuilder: (_, i) {
                                final isCurrent = i == activeIdx;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    lines[i].text,
                                    style: TextStyle(
                                      color: isCurrent
                                          ? const Color(0xFF1DB954)
                                          : Colors.white.withValues(
                                              alpha: isCurrent ? 1.0 : 0.72,
                                            ),
                                      fontSize: isCurrent ? 20 : 17,
                                      fontWeight: isCurrent
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      height: 1.4,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openUpNextQueue() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      isScrollControlled: true,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 300),
        reverseDuration: Duration(milliseconds: 220),
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.65,
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (_, _) {
              final q = widget.controller.queue;
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Row(
                      children: [
                        const Text(
                          'Up Next Queue',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${q.length} tracks',
                          style: const TextStyle(color: Color(0xFF9E9E9E)),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: q.isEmpty
                        ? const Center(
                            child: Text(
                              'Queue is empty.',
                              style: TextStyle(color: Color(0xFF9E9E9E)),
                            ),
                          )
                        : ReorderableListView.builder(
                            itemCount: q.length,
                            onReorderItem: widget.controller.reorderQueue,
                            itemBuilder: (_, i) {
                              final item = q[i];
                              final active =
                                  widget.controller.currentItem?.path ==
                                      item.path;
                              return ListTile(
                                key: ValueKey(item.path),
                                leading: MediaArtwork(
                                  item: item,
                                  size: 42,
                                  borderRadius: 6,
                                ),
                                title: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: active
                                        ? const Color(0xFF1DB954)
                                        : Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  item.artist,
                                  style: const TextStyle(
                                    color: Color(0xFF9E9E9E),
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        color: Color(0xFF8E8E8E),
                                        size: 18,
                                      ),
                                      onPressed: () =>
                                          widget.controller.removeFromQueue(i),
                                    ),
                                    const Icon(
                                      Icons.drag_handle_rounded,
                                      color: Color(0xFF8E8E8E),
                                    ),
                                  ],
                                ),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  widget.controller.playItem(item, queue: q);
                                },
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _showTopActionsMenu(MediaItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 260),
        reverseDuration: Duration(milliseconds: 200),
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.bedtime_outlined,
                color: Colors.white,
              ),
              title: const Text(
                'Sleep Timer',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _openSleepTimerSheet();
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.lyrics_outlined,
                color: Colors.white,
              ),
              title: const Text(
                'Lyrics & Notes',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _openLyricsSheet(item);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.queue_music_rounded,
                color: Colors.white,
              ),
              title: const Text(
                'Up Next Queue',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _openUpNextQueue();
              },
            ),
            if (widget.onEditTags != null)
              ListTile(
                leading: const Icon(
                  Icons.edit_note_rounded,
                  color: Colors.white,
                ),
                title: const Text(
                  'Edit Song Info (Tags)',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  widget.onEditTags!(item);
                },
              ),
            ListTile(
              leading: const Icon(
                Icons.playlist_add_rounded,
                color: Colors.white,
              ),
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
                Icons.playlist_remove_rounded,
                color: Color(0xFFE57373),
              ),
              title: const Text(
                'Remove from Home',
                style: TextStyle(color: Color(0xFFE57373)),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _confirmRemove(item);
              },
            ),
            ListTile(
              leading: const Icon(Icons.close_rounded, color: Colors.white),
              title: const Text(
                'Stop & Close',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () async {
                Navigator.of(ctx).pop();
                await widget.controller.stop();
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
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        meloOledBlackNotifier,
        meloPocketModeNotifier,
      ]),
      builder: (context, _) {
        final oled = meloOledBlackNotifier.value;
        final pocket = meloPocketModeNotifier.value;
        final item = widget.controller.currentItem;
        if (item == null) {
          return Scaffold(
            backgroundColor: oled || pocket ? Colors.black : const Color(0xFF121212),
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(
                  'Playback stopped — Go Back',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          );
        }

        final durMs = widget.controller.duration.inMilliseconds;

        return GestureDetector(
          onVerticalDragUpdate: (details) {
            if (details.delta.dy > 0 || _dragOffset > 0) {
              setState(() {
                _dragOffset = (_dragOffset + details.delta.dy).clamp(0.0, 400.0);
              });
            }
          },
          onVerticalDragEnd: (details) {
            final vy = details.primaryVelocity ?? 0;
            if (_dragOffset > 110 || vy > 500) {
              Navigator.of(context).pop();
            } else if (vy < -500) {
              setState(() => _dragOffset = 0);
              _openUpNextQueue();
            } else {
              setState(() => _dragOffset = 0);
            }
          },
          child: AnimatedContainer(
            duration: _dragOffset == 0
                ? const Duration(milliseconds: 220)
                : Duration.zero,
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, _dragOffset, 0),
            child: Scaffold(
              backgroundColor:
                  oled || pocket ? Colors.black : const Color(0xFF101010),
              body: AnimatedContainer(
                duration: pocket
                    ? Duration.zero
                    : const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                decoration: oled || pocket
                    ? const BoxDecoration(color: Colors.black)
                    : BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            _glowColor.withValues(alpha: 0.48),
                            const Color(0xFF101010),
                            const Color(0xFF101010),
                          ],
                          stops: const [0.0, 0.52, 1.0],
                        ),
                      ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Minimize',
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'NOW PLAYING',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFFBDBDBD),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                            ValueListenableBuilder<Duration?>(
                              valueListenable:
                                  widget.controller.sleepRemainingNotifier,
                              builder: (_, rem, _) {
                                if (rem == null &&
                                    !widget.controller.stopAfterCurrentTrack) {
                                  return const SizedBox.shrink();
                                }
                                final label = rem != null
                                    ? '${rem.inMinutes}:${(rem.inSeconds % 60).toString().padLeft(2, '0')}'
                                    : 'End';
                                return Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Chip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: const Color(0xFF282828),
                                    avatar: const Icon(
                                      Icons.bedtime_rounded,
                                      size: 14,
                                      color: Color(0xFF1DB954),
                                    ),
                                    label: Text(
                                      label,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            if (widget.importedPathsNotifier != null &&
                                widget.onImportItem != null)
                              ValueListenableBuilder<Set<String>>(
                                valueListenable: widget.importedPathsNotifier!,
                                builder: (_, imported, _) {
                                  final isImported =
                                      imported.contains(item.path);
                                  if (isImported) return const SizedBox.shrink();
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
                              tooltip: 'More options',
                              onPressed: () => _showTopActionsMenu(item),
                              icon: const Icon(
                                Icons.more_vert_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                  const Spacer(),
                  _buildInteractiveMediaCarousel(item),
                  const Spacer(),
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
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '${item.isVideo ? "Video" : "Song"} • ${item.artist}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xFF9E9E9E),
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                if (_deviceStatus != null) ...[
                                  const SizedBox(width: 8),
                                  Tooltip(
                                    message: _deviceStatus!.deviceLabel,
                                    child: Icon(
                                      _deviceStatus!.deviceIcon,
                                      size: 16,
                                      color: const Color(0xFF1DB954),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Tooltip(
                                    message: _deviceStatus!.outputLabel,
                                    child: Icon(
                                      _deviceStatus!.audioIcon,
                                      size: 16,
                                      color: const Color(0xFF1DB954),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      ValueListenableBuilder<Set<String>>(
                        valueListenable: widget.likedPathsNotifier,
                        builder: (_, likedSet, _) {
                          final isLiked = likedSet.contains(item.path);
                          return IconButton(
                            onPressed: () => widget.onToggleLike(item),
                            icon: Icon(
                              isLiked ? Icons.favorite : Icons.favorite_border,
                              color: isLiked
                                  ? const Color(0xFF1DB954)
                                  : Colors.white,
                              size: 28,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ValueListenableBuilder<Duration>(
                    valueListenable: widget.controller.positionNotifier,
                    builder: (context, pos, _) {
                      final activePosMs = _isScrubbing
                          ? _scrubMs.round().clamp(0, durMs > 0 ? durMs : 1)
                          : pos.inMilliseconds.clamp(0, durMs > 0 ? durMs : 1);
                      final displayPos = Duration(milliseconds: activePosMs);
                      return Column(
                        children: [
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                              trackHeight: 3.5,
                              activeTrackColor: const Color(0xFF1DB954),
                              inactiveTrackColor: const Color(0xFF3E3E3E),
                              thumbColor: Colors.white,
                            ),
                            child: Slider(
                              value: durMs > 0 ? activePosMs.toDouble() : 0.0,
                              max: durMs > 0 ? durMs.toDouble() : 1.0,
                              onChangeStart: (val) {
                                setState(() {
                                  _isScrubbing = true;
                                  _scrubMs = val;
                                });
                              },
                              onChanged: (val) {
                                setState(() => _scrubMs = val);
                              },
                              onChangeEnd: (val) {
                                setState(() => _isScrubbing = false);
                                widget.controller.seek(
                                  Duration(milliseconds: val.round()),
                                );
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _formatDuration(displayPos),
                                  style: const TextStyle(
                                    color: Color(0xFF9E9E9E),
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  _formatDuration(widget.controller.duration),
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
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        tooltip: 'Shuffle / Random',
                        onPressed: widget.controller.toggleShuffle,
                        icon: Icon(
                          Icons.shuffle_rounded,
                          color: widget.controller.shuffle
                              ? const Color(0xFF1DB954)
                              : const Color(0xFF9E9E9E),
                          size: 24,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Previous',
                        onPressed: widget.controller.previous,
                        icon: const Icon(
                          Icons.skip_previous_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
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
                            size: 36,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next',
                        onPressed: widget.controller.next,
                        icon: const Icon(
                          Icons.skip_next_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Loop / Repeat',
                        onPressed: widget.controller.cycleRepeatMode,
                        icon: Icon(
                          widget.controller.repeatMode == MeloRepeatMode.one
                              ? Icons.repeat_one_rounded
                              : Icons.repeat_rounded,
                          color:
                              widget.controller.repeatMode != MeloRepeatMode.off
                                  ? const Color(0xFF1DB954)
                                  : const Color(0xFF9E9E9E),
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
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
                            horizontal: 10,
                            vertical: 4,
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
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: () => showMeloEqualizerSheet(
                          context,
                          widget.controller,
                        ),
                        icon: Icon(
                          Icons.equalizer_rounded,
                          size: 16,
                          color: widget.controller.eqPreset != 'Flat' ||
                                  widget.controller.bassStrength > 0
                              ? const Color(0xFF1DB954)
                              : const Color(0xFFBDBDBD),
                        ),
                        label: Text(
                          'EQ',
                          style: TextStyle(
                            color: widget.controller.eqPreset != 'Flat' ||
                                    widget.controller.bassStrength > 0
                                ? const Color(0xFF1DB954)
                                : const Color(0xFFBDBDBD),
                          ),
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 4),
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
                          size: 16,
                          color: widget.controller.loopA != null
                              ? const Color(0xFF1DB954)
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
                                ? const Color(0xFF1DB954)
                                : const Color(0xFFBDBDBD),
                          ),
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: pocket
                            ? 'Exit Pocket Low-Power Mode'
                            : 'Pocket Low-Power Mode',
                        onPressed: () {
                          meloPocketModeNotifier.value =
                              !meloPocketModeNotifier.value;
                        },
                        icon: Icon(
                          Icons.battery_saver_rounded,
                          size: 18,
                          color: pocket
                              ? const Color(0xFF1DB954)
                              : const Color(0xFFBDBDBD),
                        ),
                      ),
                      const SizedBox(width: 4),
                      TextButton.icon(
                        onPressed: () => _openLyricsSheet(item),
                        icon: const Icon(Icons.lyrics_outlined, size: 16),
                        label: const Text('Lyrics'),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFBDBDBD),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: _openUpNextQueue,
                        icon: const Icon(Icons.queue_music_rounded, size: 16),
                        label: const Text('Queue'),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFBDBDBD),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            ),
          ),
        ),
          ),
        );
      },
    );
  }

  Widget _buildInteractiveMediaCarousel(MediaItem currentItem) {
    final queue = widget.controller.queue.isNotEmpty
        ? widget.controller.queue
        : [currentItem];
    _ensurePageController(queue, currentItem);

    return SizedBox(
      height: 290,
      child: NotificationListener<OverscrollNotification>(
        onNotification: (notification) {
          if (notification.overscroll > 18) {
            _showNoMoreSongsBox();
          }
          return false;
        },
        child: PageView.builder(
          controller: _coverPageController,
          itemCount: queue.length,
          physics: const BouncingScrollPhysics(),
          onPageChanged: (index) {
            if (index >= 0 &&
                index < queue.length &&
                queue[index].path != widget.controller.currentItem?.path) {
              _lastSyncedIndex = index;
              widget.controller.playItem(
                queue[index],
                queue: queue,
                previewOnly: widget.controller.isPreviewOnly,
              );
            }
          },
          itemBuilder: (context, index) {
            final pageItem = queue[index];
            final isCurrent = pageItem.path == currentItem.path;

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: GestureDetector(
                onDoubleTap: () => _triggerDoubleTapLike(pageItem),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    MediaArtwork(
                      item: pageItem,
                      size: 268,
                      borderRadius: 16,
                    ),
                    if (isCurrent && _showLikeBurst)
                      _DoubleHeartBurst(key: ValueKey(_likeBurstSeq)),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// YouTube/Instagram-style double-heart pop animation on double-tap like.
class _DoubleHeartBurst extends StatelessWidget {
  const _DoubleHeartBurst({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 760),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) {
          final popScale = t < 0.35
              ? (0.4 + (t / 0.35) * 0.8)
              : (t < 0.55 ? 1.2 - ((t - 0.35) / 0.2) * 0.2 : 1.0);
          final fade = t < 0.65 ? 1.0 : (1.0 - (t - 0.65) / 0.35).clamp(0.0, 1.0);
          final ringScale = 0.6 + t * 1.1;
          final ringOpacity = (1.0 - t).clamp(0.0, 0.55);

          return Opacity(
            opacity: fade,
            child: SizedBox(
              width: 150,
              height: 150,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.scale(
                    scale: ringScale,
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFFF3B5C)
                              .withValues(alpha: ringOpacity),
                          width: 3,
                        ),
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(24 * t, -34 * t),
                    child: Transform.rotate(
                      angle: 0.28,
                      child: Transform.scale(
                        scale: (popScale * 0.68).clamp(0.0, 1.2),
                        child: Icon(
                          Icons.favorite_rounded,
                          color: const Color(0xFF1DB954)
                              .withValues(alpha: 0.92),
                          size: 62,
                        ),
                      ),
                    ),
                  ),
                  Transform.rotate(
                    angle: -0.14 * (1 - t),
                    child: Transform.scale(
                      scale: popScale,
                      child: const Icon(
                        Icons.favorite_rounded,
                        color: Color(0xFFFF3B5C),
                        size: 86,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
