import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/media_item.dart';
import '../services/latency_monitor.dart';
import '../services/local_account_storage.dart';
import '../services/media_scanner_service.dart';
import '../services/playback_controller.dart';
import '../services/theme_accent.dart';
import '../services/video_track_service.dart';
import '../widgets/mini_player_bar.dart';
import '../widgets/new_media_prompt_dialog.dart';
import '../widgets/premium_animations.dart';
import 'account_menu_sheet.dart';
import 'artist_detail_page.dart';
import 'detected_media_page.dart';
import 'listening_stats_page.dart';
import 'mx_video_player_screen.dart';
import 'now_playing_screen.dart';
import 'playlist_detail_page.dart';
import 'tabs/home_tab.dart';
import 'tabs/library_tab.dart';
import 'tabs/search_tab.dart';
import 'view_account_page.dart';

/// Main Spotify-inspired application shell with Home, Search, Your Library,
/// Account Menu, direct full-view video player, and automatic new-media detection.
class HomeScreen extends StatefulWidget {
  HomeScreen({
    super.key,
    required this.account,
    required this.storage,
    required this.onAccountReset,
    MediaScannerService? scanner,
    this.playbackController,
    this.customScanRoots,
  })  : scanner = scanner ?? MediaScannerService();

  final LocalAccount account;
  final LocalAccountStorage storage;
  final VoidCallback onAccountReset;
  final MediaScannerService scanner;
  final PlaybackController? playbackController;
  final List<String>? customScanRoots;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late LocalAccount _account;
  late final PlaybackController _playbackController;
  final PageController _tabPageController = PageController();
  int _tabIndex = 0;
  List<MediaItem> _allDetectedMedia = const [];
  Set<String> _importedPaths = {};
  final ValueNotifier<Set<String>> _importedPathsNotifier = ValueNotifier({});
  List<MediaPlaylist> _playlists = const [];
  Set<String> _likedPaths = {};
  Set<String> _detectedLikedPaths = {};
  final ValueNotifier<Set<String>> _likedPathsNotifier = ValueNotifier({});
  final ValueNotifier<Set<String>> _allHeartedNotifier = ValueNotifier({});
  List<String> _recentPlayedPaths = const [];
  Map<String, int> _playCounts = {};
  Map<String, String> _artistImages = {};
  bool _showAllInLibrary = false;
  int _accentColorValue = 0xFF1DB954;
  bool _isScanning = false;
  bool _promptShowing = false;
  bool _nowPlayingOpen = false;

  late final LatencyMonitor _latencyMonitor;
  bool _latencyPromptShown = false;

  @override
  void initState() {
    super.initState();
    _account = widget.account;
    _playbackController = widget.playbackController ??
        PlaybackController(
          storage: widget.storage,
          onTrackPlayed: _refreshPlayStats,
        );
    _playbackController.playbackErrorNotifier.addListener(_onPlaybackError);
    _latencyMonitor = LatencyMonitor(
      onHighLatency: (_) {},
      onProblemDetected: _showProblemReportDialog,
    );
    _latencyMonitor.start();
    WidgetsBinding.instance.addObserver(this);
    _bootstrapLibrary();
  }

  void _showProblemReportDialog(AppProblemReport report) {
    if (!mounted || _latencyPromptShown) return;
    _latencyPromptShown = true;
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dismissible(
        key: const ValueKey('latency_report_dialog'),
        direction: DismissDirection.horizontal,
        onDismissed: (_) => Navigator.of(ctx).pop(),
        child: GestureDetector(
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0).abs() > 260) {
              Navigator.of(ctx).pop();
            }
          },
          child: AlertDialog(
            backgroundColor: const Color(0xFF1E1E1E),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Row(
              children: [
                const Icon(Icons.bug_report_rounded, color: Colors.orangeAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${report.kind.label} Detected',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    report.summary,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Melo v${LatencyMonitor.appVersion} captured diagnostics, environment info, and recent breadcrumbs to help fix this.\n\n'
                    'Would you like to report this on GitHub? (Swipe or tap Skip to dismiss)',
                    style: const TextStyle(
                      color: Color(0xFFBDBDBD),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text(
                  "Skip, I don't want to report",
                  style: TextStyle(color: Color(0xFF9E9E9E)),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Color(_accentColorValue),
                  foregroundColor: Colors.black,
                ),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  VideoTrackService.openExternalUrl(
                    LatencyMonitor.buildDetailedGitHubIssueUrl(report),
                  );
                },
                icon: const Icon(Icons.bug_report_rounded, size: 18),
                label: const Text(
                  'Report on GitHub',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onPlaybackError() {
    final msg = _playbackController.playbackErrorNotifier.value;
    if (msg != null && msg.isNotEmpty && mounted) {
      _latencyMonitor.recordPlaybackError(
        msg,
        trackTitle: _playbackController.currentItem?.title,
      );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFF282828),
            content: Text(msg, style: const TextStyle(color: Colors.white)),
          ),
        );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _latencyMonitor.dispose();
    _playbackController.playbackErrorNotifier.removeListener(_onPlaybackError);
    _tabPageController.dispose();
    _importedPathsNotifier.dispose();
    _likedPathsNotifier.dispose();
    _allHeartedNotifier.dispose();
    _playbackController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _playbackController.setAppInBackground(false);
      _scanForMedia();
    } else if (state == AppLifecycleState.paused) {
      _playbackController.setAppInBackground(true);
      if (_playbackController.isPlaying) {
        _playbackController.showPlaybackNotification();
      }
    }
    // Audio keeps playing smoothly in background on minimize/screen lock.
  }

  Future<void> _bootstrapLibrary() async {
    final cached = (await widget.storage.loadCachedMedia()).where((item) {
      final ext = item.extension.toLowerCase();
      return MediaScannerService.audioExtensions.contains(ext) ||
          MediaScannerService.videoExtensions.contains(ext);
    }).toList();
    final customTags = await widget.storage.loadCustomTags();
    final appliedCached = _applyCustomTags(cached, customTags);
    final imported = await widget.storage.loadImportedPaths();
    final playlists = await widget.storage.loadPlaylists();
    final liked = await widget.storage.loadLikedPaths();
    final showAll = await widget.storage.loadShowAllInLibrary();
    final firstShown = await widget.storage.loadFirstImportPromptShown();
    final accent = await widget.storage.loadAccentColor();
    final oledBlack = await widget.storage.loadOledBlack();
    final (eqPreset, eqBass) = await widget.storage.loadEqualizer();
    final (queuePaths, currentPath) = await widget.storage.loadQueue();
    final (recentPaths, counts) = await widget.storage.loadPlayStats();
    final artistImages = await widget.storage.loadArtistImages();

    if (!mounted) return;
    setState(() {
      _allDetectedMedia = appliedCached;
      _importedPaths = imported;
      _importedPathsNotifier.value = imported;
      _playlists = playlists;
      _likedPaths = liked;
      _likedPathsNotifier.value = liked;
      _allHeartedNotifier.value = {...liked, ..._detectedLikedPaths};
      _recentPlayedPaths = recentPaths;
      _playCounts = counts;
      _artistImages = artistImages;
      _showAllInLibrary = showAll;
      _accentColorValue = accent;
    });
    meloAccentNotifier.value = Color(accent);
    meloOledBlackNotifier.value = oledBlack;
    if (eqPreset != 'Flat' || eqBass > 0) {
      unawaited(
        _playbackController.setEqualizer(
          preset: eqPreset,
          bassStrength: eqBass,
        ),
      );
    }

    if (queuePaths.isNotEmpty) {
      final restored = appliedCached
          .where((e) => queuePaths.contains(e.path))
          .toList();
      if (restored.isNotEmpty) {
        _playbackController.restoreQueue(
          restored,
          currentPath: currentPath,
        );
      }
    }

    await _scanForMedia();

    if (!firstShown && mounted) {
      await widget.storage.saveFirstImportPromptShown(true);
      if (mounted) _showFirstTimeImportDialog();
    }
  }

  List<MediaItem> _applyCustomTags(
    List<MediaItem> items,
    Map<String, Map<String, String>> customTags,
  ) {
    if (customTags.isEmpty) return items;
    return items.map((item) {
      final t = customTags[item.path];
      if (t == null) return item;
      return item.copyWith(
        title: t['title'],
        artist: t['artist'],
        album: t['album'],
      );
    }).toList();
  }

  Future<void> _showFirstTimeImportDialog() async {
    final wantImport = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('first_import_dialog'),
        backgroundColor: const Color(0xFF222222),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          "Let's get started",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          "Let's start with selecting the song you want to import.",
          style: TextStyle(color: Color(0xFFBDBDBD), fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Later',
              style: TextStyle(color: Color(0xFF9E9E9E)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1DB954),
              foregroundColor: Colors.black,
            ),
            child: const Text(
              'Select Songs',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (wantImport == true && mounted) {
      _openDetectedMediaPage();
    }
  }

  Future<void> _scanForMedia() async {
    if (_isScanning) return;
    setState(() => _isScanning = true);
    final sw = Stopwatch()..start();

    try {
      final hasBaseline = await widget.storage.hasBaselineScan();
      final knownPaths = await widget.storage.loadKnownPaths();

      final result = await widget.scanner.scanDevice(
        knownPaths: knownPaths,
        detectNewFiles: hasBaseline,
        customRoots: widget.customScanRoots,
      );

      final customTags = await widget.storage.loadCustomTags();
      final taggedItems = _applyCustomTags(result.allItems, customTags);
      await widget.storage.saveCachedMedia(taggedItems);

      sw.stop();
      if (!mounted) return;
      _latencyMonitor.recordOperationLatency(sw.elapsed);
      setState(() {
        _allDetectedMedia = taggedItems;
        _isScanning = false;
      });

      if (result.newlyAddedItems.isNotEmpty && !_promptShowing) {
        _showNewMediaPrompt(result.newlyAddedItems);
      }
    } catch (_) {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<void> _showNewMediaPrompt(List<MediaItem> newItems) async {
    _promptShowing = true;
    final action = await showDialog<NewMediaAction>(
      context: context,
      builder: (_) => NewMediaPromptDialog(newItems: newItems),
    );
    _promptShowing = false;

    if (!mounted || action == null || action == NewMediaAction.dismiss) return;

    await _importItems(newItems);
    if (action == NewMediaAction.addToPlaylist && mounted) {
      await _addMultipleToPlaylist(newItems);
    } else if (action == NewMediaAction.addToApp && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added ${newItems.length} item${newItems.length == 1 ? '' : 's'} to Melo.',
          ),
          backgroundColor: const Color(0xFF282828),
        ),
      );
    }
  }

  Future<void> _importItems(List<MediaItem> items) async {
    final updated = Set<String>.from(_importedPaths)
      ..addAll(items.map((e) => e.path));
    // Promote any liked audio songs from Detected Media into Liked Songs;
    // liked videos stay out of Liked Songs playlist.
    final updatedLiked = Set<String>.from(_likedPaths);
    final updatedDetectedLiked = Set<String>.from(_detectedLikedPaths);
    var likedChanged = false;
    for (final item in items) {
      if (updatedDetectedLiked.remove(item.path) && item.isAudio) {
        updatedLiked.add(item.path);
        likedChanged = true;
      }
    }
    setState(() {
      _importedPaths = updated;
      _importedPathsNotifier.value = updated;
      _detectedLikedPaths = updatedDetectedLiked;
      if (likedChanged) {
        _likedPaths = updatedLiked;
        _likedPathsNotifier.value = updatedLiked;
      }
      _allHeartedNotifier.value = {..._likedPaths, ..._detectedLikedPaths};
    });
    await widget.storage.saveImportedPaths(updated);
    if (likedChanged) {
      await widget.storage.saveLikedPaths(updatedLiked);
    }
  }

  Future<void> _removeFromImported(MediaItem item) async {
    if (_playbackController.currentItem?.path == item.path) {
      await _playbackController.stop();
    }
    final updated = Set<String>.from(_importedPaths)..remove(item.path);
    final updatedRecent =
        _recentPlayedPaths.where((p) => p != item.path).toList();
    final updatedCounts = Map<String, int>.from(_playCounts)..remove(item.path);
    setState(() {
      _importedPaths = updated;
      _importedPathsNotifier.value = updated;
      _recentPlayedPaths = updatedRecent;
      _playCounts = updatedCounts;
    });
    await widget.storage.saveImportedPaths(updated);
    await widget.storage.removeFromPlayStats(item.path);
  }

  Future<void> _toggleLike(MediaItem item) async {
    // Unimported items (songs or videos in All Detected Media) stay in
    // _detectedLikedPaths so they never appear in the Liked Songs playlist.
    if (!_importedPaths.contains(item.path)) {
      final updatedDetected = Set<String>.from(_detectedLikedPaths);
      if (updatedDetected.contains(item.path)) {
        updatedDetected.remove(item.path);
      } else {
        updatedDetected.add(item.path);
      }
      setState(() {
        _detectedLikedPaths = updatedDetected;
        _allHeartedNotifier.value = {..._likedPaths, ...updatedDetected};
      });
      return;
    }

    final updated = Set<String>.from(_likedPaths);
    if (updated.contains(item.path)) {
      updated.remove(item.path);
    } else {
      updated.add(item.path);
    }
    setState(() {
      _likedPaths = updated;
      _likedPathsNotifier.value = updated;
      _allHeartedNotifier.value = {...updated, ..._detectedLikedPaths};
    });
    await widget.storage.saveLikedPaths(updated);
  }

  Future<void> _createPlaylistDialog({
    List<MediaItem> initialItems = const [],
  }) async {
    final defaultName = 'My playlist #${_playlists.length + 1}';
    final ctrl = TextEditingController(text: defaultName);
    ctrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: defaultName.length,
    );
    final name = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (ctx) {
        var dx = 0.0;
        var dy = 0.0;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (d) {
              setDialogState(() {
                dy = (dy + d.delta.dy).clamp(-260.0, 260.0);
              });
            },
            onVerticalDragEnd: (d) {
              final vel = d.primaryVelocity ?? 0;
              if (dy.abs() > 85 || vel.abs() > 480) {
                Navigator.of(ctx).pop();
              } else {
                setDialogState(() => dy = 0);
              }
            },
            onHorizontalDragUpdate: (d) {
              setDialogState(() {
                dx = (dx + d.delta.dx).clamp(-260.0, 260.0);
              });
            },
            onHorizontalDragEnd: (d) {
              final vel = d.primaryVelocity ?? 0;
              if (dx.abs() > 85 || vel.abs() > 480) {
                Navigator.of(ctx).pop();
              } else {
                setDialogState(() => dx = 0);
              }
            },
            child: AnimatedContainer(
              duration: (dx == 0 && dy == 0)
                  ? const Duration(milliseconds: 200)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(dx, dy, 0),
              child: Dialog.fullscreen(
                backgroundColor: const Color(0xFF2E2E2E),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Give your playlist a name',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 28),
                        TextField(
                          controller: ctrl,
                          autofocus: true,
                          maxLength: 50,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                          cursorColor: const Color(0xFF1ED760),
                          decoration: const InputDecoration(
                            counterText: '',
                            hintText: 'My playlist',
                            hintStyle: TextStyle(color: Color(0xFF8E8E8E)),
                            enabledBorder: UnderlineInputBorder(
                              borderSide: BorderSide(color: Color(0xFF7A7A7A)),
                            ),
                            focusedBorder: UnderlineInputBorder(
                              borderSide: BorderSide(
                                color: Colors.white,
                                width: 1.5,
                              ),
                            ),
                          ),
                          onSubmitted: (val) =>
                              Navigator.of(ctx).pop(val.trim()),
                        ),
                        const SizedBox(height: 36),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            OutlinedButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side:
                                    const BorderSide(color: Color(0xFF7A7A7A)),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 28,
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                              child: const Text(
                                'Cancel',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            ElevatedButton(
                              onPressed: () =>
                                  Navigator.of(ctx).pop(ctrl.text.trim()),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1ED760),
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 30,
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                              child: const Text(
                                'Create',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ],
                        ),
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
    ctrl.dispose();

    if (name == null || name.isEmpty) return;
    final created = MediaPlaylist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      itemPaths: initialItems.map((e) => e.path).toList(),
    );
    final updated = [created, ..._playlists];
    setState(() => _playlists = updated);
    await widget.storage.savePlaylists(updated);
  }

  Future<void> _renamePlaylist(MediaPlaylist playlist) async {
    final ctrl = TextEditingController(text: playlist.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF222222),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Rename Playlist',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 50,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(counterText: ''),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF9E9E9E)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Color(_accentColorValue),
              foregroundColor: Colors.black,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (newName == null || newName.isEmpty) return;
    final updated = _playlists
        .map((pl) => pl.id == playlist.id ? pl.copyWith(name: newName) : pl)
        .toList();
    setState(() => _playlists = updated);
    await widget.storage.savePlaylists(updated);
  }

  Future<void> _deletePlaylist(MediaPlaylist playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF222222),
        title: const Text(
          'Delete Playlist?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Delete "${playlist.name}"? Your songs will remain in Melo.',
          style: const TextStyle(color: Color(0xFFBDBDBD)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE57373),
              foregroundColor: Colors.black,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final updated = _playlists.where((pl) => pl.id != playlist.id).toList();
    setState(() => _playlists = updated);
    await widget.storage.savePlaylists(updated);
  }

  Future<void> _addMultipleToPlaylist(List<MediaItem> items) async {
    if (_playlists.isEmpty) {
      await _createPlaylistDialog(initialItems: items);
      return;
    }

    final chosen = await showModalBottomSheet<MediaPlaylist>(
      context: context,
      backgroundColor: const Color(0xFF222222),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Add to Playlist',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_rounded, color: Colors.white),
              title: const Text(
                'Create new playlist',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _createPlaylistDialog(initialItems: items);
              },
            ),
            ..._playlists.map(
              (pl) => ListTile(
                leading: const Icon(
                  Icons.queue_music_rounded,
                  color: Color(0xFFBDBDBD),
                ),
                title: Text(
                  pl.name,
                  style: const TextStyle(color: Colors.white),
                ),
                subtitle: Text(
                  '${pl.itemPaths.length} items',
                  style: const TextStyle(color: Color(0xFF9E9E9E)),
                ),
                onTap: () => Navigator.of(ctx).pop(pl),
              ),
            ),
          ],
        ),
      ),
    );

    if (chosen == null) return;
    final merged =
        <String>{...chosen.itemPaths, ...items.map((e) => e.path)}.toList();
    final updated = _playlists
        .map((pl) => pl.id == chosen.id ? pl.copyWith(itemPaths: merged) : pl)
        .toList();
    setState(() => _playlists = updated);
    await widget.storage.savePlaylists(updated);
  }

  void _playMedia(
    MediaItem item,
    List<MediaItem> queue, {
    bool openDetail = false,
    bool previewOnly = false,
  }) {
    _playbackController.playItem(
      item,
      queue: queue,
      previewOnly: previewOnly,
    );
    // Videos and explicit detail requests open directly into the full-view player.
    if (item.isVideo || openDetail) {
      _openNowPlaying();
    }
  }

  Future<void> _refreshPlayStats() async {
    final (recentPaths, counts) = await widget.storage.loadPlayStats();
    if (mounted) {
      setState(() {
        _recentPlayedPaths = recentPaths;
        _playCounts = counts;
      });
    }
  }

  void _shufflePlayAll() {
    final imported = _allDetectedMedia
        .where((e) => _importedPaths.contains(e.path))
        .toList();
    if (imported.isEmpty) return;
    if (!_playbackController.shuffle) {
      _playbackController.toggleShuffle();
    }
    final shuffled = List<MediaItem>.from(imported)..shuffle();
    _playMedia(shuffled.first, shuffled);
  }

  Future<void> _editTrackTags(MediaItem item) async {
    final titleCtrl = TextEditingController(text: item.title);
    final artistCtrl = TextEditingController(text: item.artist);
    final albumCtrl = TextEditingController(text: item.album);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF222222),
        title: const Text(
          'Edit Song Info',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Title',
                labelStyle: TextStyle(color: Color(0xFF9E9E9E)),
              ),
            ),
            TextField(
              controller: artistCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Artist',
                labelStyle: TextStyle(color: Color(0xFF9E9E9E)),
              ),
            ),
            TextField(
              controller: albumCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Album',
                labelStyle: TextStyle(color: Color(0xFF9E9E9E)),
              ),
            ),
          ],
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
              backgroundColor: const Color(0xFF1DB954),
              foregroundColor: Colors.black,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true && mounted) {
      final newTitle =
          titleCtrl.text.trim().isEmpty ? item.title : titleCtrl.text.trim();
      final newArtist =
          artistCtrl.text.trim().isEmpty ? item.artist : artistCtrl.text.trim();
      final newAlbum =
          albumCtrl.text.trim().isEmpty ? item.album : albumCtrl.text.trim();
      await widget.storage.saveCustomTag(
        path: item.path,
        title: newTitle,
        artist: newArtist,
        album: newAlbum,
      );
      setState(() {
        _allDetectedMedia = _allDetectedMedia
            .map(
              (e) => e.path == item.path
                  ? e.copyWith(
                      title: newTitle,
                      artist: newArtist,
                      album: newAlbum,
                    )
                  : e,
            )
            .toList();
      });
    }
    titleCtrl.dispose();
    artistCtrl.dispose();
    albumCtrl.dispose();
  }

  void _openNowPlaying() {
    if (_nowPlayingOpen || !mounted) return;
    final current = _playbackController.currentItem;
    if (current == null) return;
    _nowPlayingOpen = true;
    final targetScreen = current.isVideo
        ? MxVideoPlayerScreen(
            controller: _playbackController,
            likedPathsNotifier: _allHeartedNotifier,
            onToggleLike: _toggleLike,
            onAddToPlaylist: (item) => _addMultipleToPlaylist([item]),
            onRemoveFromImported: _removeFromImported,
            importedPathsNotifier: _importedPathsNotifier,
            onImportItem: (item) => _importItems([item]),
          )
        : NowPlayingScreen(
            controller: _playbackController,
            storage: widget.storage,
            likedPathsNotifier: _allHeartedNotifier,
            onToggleLike: _toggleLike,
            onAddToPlaylist: (item) => _addMultipleToPlaylist([item]),
            onRemoveFromImported: _removeFromImported,
            importedPathsNotifier: _importedPathsNotifier,
            onImportItem: (item) => _importItems([item]),
            onEditTags: _editTrackTags,
          );
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => targetScreen,
        transitionsBuilder: (_, animation, _, child) {
          final offset = Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          );
          return SlideTransition(position: offset, child: child);
        },
      ),
    ).whenComplete(() => _nowPlayingOpen = false);
  }

  Widget _buildMiniPlayer() {
    return MiniPlayerBar(
      controller: _playbackController,
      likedPaths: _likedPaths,
      onToggleLike: _toggleLike,
      onTapOpen: _openNowPlaying,
    );
  }

  void _openLikedSongsPage() {
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final likedItems = _allDetectedMedia
        .where(
          (e) =>
              e.isAudio &&
              _importedPaths.contains(e.path) &&
              _likedPaths.contains(e.path),
        )
        .toList();
    Navigator.of(context).push(
      meloSmoothRoute<void>(
        PlaylistDetailPage(
          title: 'Liked Songs',
          items: likedItems,
          allAvailableMedia: _allDetectedMedia,
          controller: _playbackController,
          isLikedPlaylist: true,
          onPlayItem: _playMedia,
          onAddItems: (items) async {
            final updated = Set<String>.from(_likedPaths)
              ..addAll(items.map((e) => e.path));
            setState(() => _likedPaths = updated);
            await widget.storage.saveLikedPaths(updated);
          },
          onRemoveFromPlaylist: (item) async {
            final updated = Set<String>.from(_likedPaths)..remove(item.path);
            setState(() => _likedPaths = updated);
            await widget.storage.saveLikedPaths(updated);
          },
          onAddToAnotherPlaylist: (item) => _addMultipleToPlaylist([item]),
          onExcludeItem: _removeFromImported,
          miniPlayer: _buildMiniPlayer(),
        ),
      ),
    );
  }

  void _openGroupPage(String title, List<MediaItem> groupItems) {
    Navigator.of(context).push(
      meloSmoothRoute<void>(
        PlaylistDetailPage(
          title: title,
          items: groupItems,
          allAvailableMedia: _allDetectedMedia,
          controller: _playbackController,
          isLikedPlaylist: false,
          onPlayItem: _playMedia,
          onAddItems: (items) => _importItems(items),
          onRemoveFromPlaylist: _removeFromImported,
          onAddToAnotherPlaylist: (item) => _addMultipleToPlaylist([item]),
          onExcludeItem: _removeFromImported,
          miniPlayer: _buildMiniPlayer(),
        ),
      ),
    );
  }

  void _openPlaylistPage(MediaPlaylist playlist) {
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final plItems = _allDetectedMedia
        .where((e) => playlist.itemPaths.contains(e.path))
        .toList();
    Navigator.of(context).push(
      meloSmoothRoute<void>(
        PlaylistDetailPage(
          title: playlist.name,
          items: plItems,
          allAvailableMedia: _allDetectedMedia,
          controller: _playbackController,
          isLikedPlaylist: false,
          onPlayItem: _playMedia,
          onAddItems: (items) async {
            final merged = <String>{
              ...playlist.itemPaths,
              ...items.map((e) => e.path),
            }.toList();
            final updated = _playlists
                .map(
                  (pl) => pl.id == playlist.id
                      ? pl.copyWith(itemPaths: merged)
                      : pl,
                )
                .toList();
            setState(() => _playlists = updated);
            await widget.storage.savePlaylists(updated);
          },
          onRemoveFromPlaylist: (item) async {
            final remaining =
                playlist.itemPaths.where((p) => p != item.path).toList();
            final updated = _playlists
                .map(
                  (pl) => pl.id == playlist.id
                      ? pl.copyWith(itemPaths: remaining)
                      : pl,
                )
                .toList();
            setState(() => _playlists = updated);
            await widget.storage.savePlaylists(updated);
          },
          onAddToAnotherPlaylist: (item) => _addMultipleToPlaylist([item]),
          onExcludeItem: _removeFromImported,
          playlistId: playlist.id,
          customCoverPath: playlist.customCoverPath,
          onRenamePlaylist: (newName) async {
            final updated = _playlists
                .map((pl) => pl.id == playlist.id ? pl.copyWith(name: newName) : pl)
                .toList();
            setState(() => _playlists = updated);
            await widget.storage.savePlaylists(updated);
          },
          onUpdateCover: (coverPath) async {
            final updated = _playlists
                .map(
                  (pl) => pl.id == playlist.id
                      ? (coverPath == null
                          ? pl.copyWith(clearCustomCover: true)
                          : pl.copyWith(customCoverPath: coverPath))
                      : pl,
                )
                .toList();
            setState(() => _playlists = updated);
            await widget.storage.savePlaylists(updated);
          },
          miniPlayer: _buildMiniPlayer(),
        ),
      ),
    );
  }

  void _openDetectedMediaPage() {
    Navigator.of(context).push(
      meloSmoothRoute<void>(
        DetectedMediaPage(
          allMedia: _allDetectedMedia,
          importedPaths: _importedPaths,
          importedPathsNotifier: _importedPathsNotifier,
          likedPathsNotifier: _allHeartedNotifier,
          onToggleLike: _toggleLike,
          onImportItems: _importItems,
          onAddToPlaylist: _addMultipleToPlaylist,
          onPlayItem: (item, queue) {
            final isImported = _importedPaths.contains(item.path);
            _playMedia(
              item,
              queue,
              openDetail: true,
              previewOnly: !isImported,
            );
          },
          onExitStopPreview: () {
            final current = _playbackController.currentItem;
            if (current != null && !_importedPaths.contains(current.path)) {
              _playbackController.stop();
            }
          },
          miniPlayer: _buildMiniPlayer(),
        ),
      ),
    );
  }

  void _openArtistDetailPage(String artistName, List<MediaItem> items) {
    Navigator.of(context).push(
      meloSmoothRoute<void>(
        ArtistDetailPage(
          artistName: artistName,
          items: items,
          storage: widget.storage,
          initialImagePath: _artistImages[artistName.trim().toLowerCase()],
          playCounts: _playCounts,
          playlists: _playlists,
          allMedia: _allDetectedMedia
              .where((e) => _importedPaths.contains(e.path))
              .toList(),
          artistImages: _artistImages,
          onArtistImageUpdated: (savedPath) {
            setState(() {
              final next = Map<String, String>.from(_artistImages);
              if (savedPath == null || savedPath.isEmpty) {
                next.remove(artistName.trim().toLowerCase());
              } else {
                next[artistName.trim().toLowerCase()] = savedPath;
              }
              _artistImages = next;
            });
          },
          onRenameArtist: (newName) async {
            final matching = _allDetectedMedia
                .where((e) => e.artist.toLowerCase() == artistName.toLowerCase())
                .toList();
            for (final item in matching) {
              await widget.storage.saveCustomTag(
                path: item.path,
                title: item.title,
                artist: newName,
                album: item.album,
              );
            }
            if (!mounted) return;
            setState(() {
              _allDetectedMedia = _allDetectedMedia
                  .map(
                    (e) => e.artist.toLowerCase() == artistName.toLowerCase()
                        ? e.copyWith(artist: newName)
                        : e,
                  )
                  .toList();
            });
          },
          onOpenPlaylist: _openPlaylistPage,
          onOpenOtherArtist: _openArtistDetailPage,
          onPlayItem: (item, queue) =>
              _playMedia(item, queue, openDetail: true),
          onAddToPlaylist: (item) => _addMultipleToPlaylist([item]),
          miniPlayer: _buildMiniPlayer(),
        ),
      ),
    );
  }

  void _openAnalyticsPage() {
    final imported = _allDetectedMedia
        .where((e) => _importedPaths.contains(e.path))
        .toList();
    Navigator.of(context).push(
      meloSmoothRoute<void>(
        ListeningStatsPage(
          storage: widget.storage,
          allMedia: imported.isNotEmpty ? imported : _allDetectedMedia,
          artistImages: _artistImages,
          onPlayItem: (item, queue) =>
              _playMedia(item, queue, openDetail: true),
          onOpenArtistGroup: _openArtistDetailPage,
          onOpenAlbumGroup: _openGroupPage,
          miniPlayer: _buildMiniPlayer(),
        ),
      ),
    );
  }

  Future<void> _createAlbumFlow() async {
    final nameCtrl = TextEditingController();
    final albumName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF222222),
        title: const Text(
          'Create Album',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          maxLength: 50,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            counterText: '',
            hintText: 'Album name',
            hintStyle: TextStyle(color: Color(0xFF8E8E8E)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(nameCtrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Color(_accentColorValue),
              foregroundColor: Colors.black,
            ),
            child: const Text('Next'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (albumName == null || albumName.isEmpty || !mounted) return;

    final picked = await _pickMediaForTagUpdate(
      title: 'Add songs to "$albumName"',
    );
    if (picked == null || picked.isEmpty) return;

    final pickedPaths = picked.map((e) => e.path).toSet();
    for (final item in picked) {
      await widget.storage.saveCustomTag(
        path: item.path,
        title: item.title,
        artist: item.artist,
        album: albumName,
      );
    }
    if (!mounted) return;
    setState(() {
      _allDetectedMedia = _allDetectedMedia
          .map(
            (e) => pickedPaths.contains(e.path)
                ? e.copyWith(album: albumName)
                : e,
          )
          .toList();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Created album "$albumName" (${picked.length} items)'),
      ),
    );
  }

  Future<void> _createCreatorFlow() async {
    final nameCtrl = TextEditingController();
    final creatorName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF222222),
        title: const Text(
          'Create Creator',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          maxLength: 50,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            counterText: '',
            hintText: 'Creator / Artist name',
            hintStyle: TextStyle(color: Color(0xFF8E8E8E)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(nameCtrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Color(_accentColorValue),
              foregroundColor: Colors.black,
            ),
            child: const Text('Next'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (creatorName == null || creatorName.isEmpty || !mounted) return;

    final picked = await _pickMediaForTagUpdate(
      title: 'Assign songs to $creatorName',
    );
    if (picked != null && picked.isNotEmpty) {
      final pickedPaths = picked.map((e) => e.path).toSet();
      for (final item in picked) {
        await widget.storage.saveCustomTag(
          path: item.path,
          title: item.title,
          artist: creatorName,
          album: item.album,
        );
      }
      if (mounted) {
        setState(() {
          _allDetectedMedia = _allDetectedMedia
              .map(
                (e) => pickedPaths.contains(e.path)
                    ? e.copyWith(artist: creatorName)
                    : e,
              )
              .toList();
        });
      }
    }
    if (!mounted) return;
    final creatorItems = _allDetectedMedia
        .where((e) => e.artist.toLowerCase() == creatorName.toLowerCase())
        .toList();
    _openArtistDetailPage(creatorName, creatorItems);
  }

  Future<List<MediaItem>?> _pickMediaForTagUpdate({required String title}) {
    final source = _allDetectedMedia
        .where((e) => _importedPaths.contains(e.path))
        .toList();
    final pool = source.isNotEmpty ? source : _allDetectedMedia;
    return showModalBottomSheet<List<MediaItem>>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final chosen = <String>{};
        var query = '';
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filtered = query.isEmpty
                ? pool
                : pool.where((e) {
                    final q = query.toLowerCase();
                    return e.title.toLowerCase().contains(q) ||
                        e.artist.toLowerCase().contains(q);
                  }).toList();
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.72,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          ElevatedButton(
                            onPressed: chosen.isEmpty
                                ? null
                                : () => Navigator.of(ctx).pop(
                                      pool
                                          .where((e) => chosen.contains(e.path))
                                          .toList(),
                                    ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Color(_accentColorValue),
                              foregroundColor: Colors.black,
                            ),
                            child: Text('Done (${chosen.length})'),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: TextField(
                        onChanged: (v) =>
                            setModalState(() => query = v.trim()),
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Search songs or videos...',
                          hintStyle: const TextStyle(color: Color(0xFF8E8E8E)),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF8E8E8E),
                          ),
                          filled: true,
                          fillColor: const Color(0xFF282828),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final item = filtered[i];
                          final checked = chosen.contains(item.path);
                          return CheckboxListTile(
                            value: checked,
                            activeColor: Color(_accentColorValue),
                            checkColor: Colors.black,
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white),
                            ),
                            subtitle: Text(
                              '${item.artist} • ${item.album}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFF9E9E9E)),
                            ),
                            onChanged: (v) {
                              setModalState(() {
                                if (v == true) {
                                  chosen.add(item.path);
                                } else {
                                  chosen.remove(item.path);
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  int _playlistPlayScore(MediaPlaylist pl) {
    var score = 0;
    for (final p in pl.itemPaths) {
      score += _playCounts[p] ?? 0;
    }
    return score;
  }

  Future<void> _openOrganizePlaylistsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Organize Playlists',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Liked Songs stays at top • Sort playlists by most listened',
                  style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 12),
                ),
                const SizedBox(height: 10),
                if (_playlists.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Color(_accentColorValue),
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () async {
                          final sorted = List<MediaPlaylist>.from(_playlists)
                            ..sort((a, b) {
                              final pinCmp = (b.isPinned ? 1 : 0)
                                  .compareTo(a.isPinned ? 1 : 0);
                              if (pinCmp != 0) return pinCmp;
                              return _playlistPlayScore(b)
                                  .compareTo(_playlistPlayScore(a));
                            });
                          setState(() => _playlists = sorted);
                          setModalState(() {});
                          await widget.storage.savePlaylists(sorted);
                        },
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: const Text(
                          'Auto-Organize by Most Listened',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                if (_playlists.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No playlists yet.',
                      style: TextStyle(color: Color(0xFF9E9E9E)),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _playlists.length,
                      itemBuilder: (_, i) {
                        final pl = _playlists[i];
                        final plays = _playlistPlayScore(pl);
                        return ListTile(
                          leading: Icon(
                            pl.isPinned
                                ? Icons.push_pin_rounded
                                : Icons.folder_rounded,
                            color: pl.isPinned
                                ? Color(_accentColorValue)
                                : Colors.white,
                          ),
                          title: Text(
                            pl.name,
                            style: const TextStyle(color: Colors.white),
                          ),
                          subtitle: Text(
                            '$plays plays • ${pl.itemPaths.length} items',
                            style: const TextStyle(color: Color(0xFF9E9E9E)),
                          ),
                          trailing: IconButton(
                            tooltip: pl.isPinned ? 'Unpin' : 'Pin to top',
                            icon: Icon(
                              pl.isPinned
                                  ? Icons.push_pin_rounded
                                  : Icons.push_pin_outlined,
                              color: pl.isPinned
                                  ? Color(_accentColorValue)
                                  : const Color(0xFF9E9E9E),
                            ),
                            onPressed: () async {
                              final updated = _playlists
                                  .map(
                                    (e) => e.id == pl.id
                                        ? e.copyWith(isPinned: !e.isPinned)
                                        : e,
                                  )
                                  .toList()
                                ..sort(
                                  (a, b) => (b.isPinned ? 1 : 0)
                                      .compareTo(a.isPinned ? 1 : 0),
                                );
                              setState(() => _playlists = updated);
                              setModalState(() {});
                              await widget.storage.savePlaylists(updated);
                            },
                          ),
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

  void _goToAccountTab() {
    setState(() => _tabIndex = 3);
    _tabPageController.animateToPage(
      3,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _openViewAccountPage() {
    final imported = _allDetectedMedia
        .where((e) => _importedPaths.contains(e.path))
        .toList();
    Navigator.of(context).push(
      meloSmoothRoute<void>(
        ViewAccountPage(
          account: _account,
          storage: widget.storage,
          allMedia: imported.isNotEmpty ? imported : _allDetectedMedia,
          playCounts: _playCounts,
          playlistCount: _playlists.length,
          artistImages: _artistImages,
          onAccountUpdated: (updated) {
            if (mounted) setState(() => _account = updated);
          },
          onArtistImagesUpdated: (updated) {
            if (mounted) setState(() => _artistImages = updated);
          },
          onPlayItem: _playMedia,
          onOpenAnalytics: _openAnalyticsPage,
          onOpenArtistPage: _openArtistDetailPage,
          onOpenSettings: _openMenu,
        ),
      ),
    );
  }

  Future<void> _cleanMessyFilenames() async {
    final clutter = RegExp(
      r'(\[?\s*(official\s*(video|audio|music\s*video|lyric\s*video)|hd|4k|128\s*kbps|320\s*kbps|mp3|lyrics?)\s*\]?|\(?\s*(official\s*(video|audio|music\s*video|lyric\s*video)|hd|4k|128\s*kbps|320\s*kbps|mp3|lyrics?)\s*\)?|ytdown\.com|youtube)',
      caseSensitive: false,
    );
    var cleanedCount = 0;
    final updated = <MediaItem>[];
    for (final item in _allDetectedMedia) {
      if (!_importedPaths.contains(item.path)) {
        updated.add(item);
        continue;
      }
      final nextTitle = item.title
          .replaceAll(clutter, '')
          .replaceAll('_', ' ')
          .replaceAll(RegExp(r'\s{2,}'), ' ')
          .trim();
      if (nextTitle.isNotEmpty && nextTitle != item.title) {
        cleanedCount++;
        await widget.storage.saveCustomTag(
          path: item.path,
          title: nextTitle,
          artist: item.artist,
          album: item.album,
        );
        updated.add(item.copyWith(title: nextTitle));
      } else {
        updated.add(item);
      }
    }
    if (!mounted) return;
    setState(() => _allDetectedMedia = updated);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          cleanedCount == 0
              ? 'All imported song titles are already clean!'
              : 'Cleaned $cleanedCount song title${cleanedCount == 1 ? '' : 's'}',
        ),
      ),
    );
  }

  Future<void> _openBackupRestoreSheet() async {
    final pasteCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.viewInsetsOf(ctx).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Backup & Restore (.melo)',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Export your playlists, liked songs, custom tags, and stats to JSON, or paste a backup to restore.',
              style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () async {
                final jsonStr = await widget.storage.exportBackupJson();
                await Clipboard.setData(ClipboardData(text: jsonStr));
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Melo backup copied to clipboard!'),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copy Backup JSON'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Color(_accentColorValue),
                foregroundColor: Colors.black,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: pasteCtrl,
              maxLines: 3,
              style: const TextStyle(color: Colors.white, fontSize: 12),
              decoration: InputDecoration(
                hintText: 'Paste backup JSON here to restore...',
                hintStyle: const TextStyle(color: Color(0xFF7A7A7A)),
                filled: true,
                fillColor: const Color(0xFF282828),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () async {
                final ok =
                    await widget.storage.importBackupJson(pasteCtrl.text.trim());
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (ok) {
                  await _bootstrapLibrary();
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? 'Backup restored successfully!'
                            : 'Invalid backup JSON.',
                      ),
                    ),
                  );
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFF555555)),
              ),
              child: const Text('Restore from JSON'),
            ),
          ],
        ),
      ),
    );
    pasteCtrl.dispose();
  }

  void _openMenu() {
    Navigator.of(context).push(
      meloSmoothRoute<void>(
        AccountMenuSheet(
          account: _account,
          allMedia: _allDetectedMedia,
          showAllInLibrary: _showAllInLibrary,
          accentColorValue: _accentColorValue,
          onAccentColorChanged: (argb) async {
            setState(() => _accentColorValue = argb);
            meloAccentNotifier.value = Color(argb);
            await widget.storage.saveAccentColor(argb);
          },
          onOpenViewAccount: _openViewAccountPage,
          onOpenAnalytics: _openAnalyticsPage,
          onOpenDetectedMedia: _openDetectedMediaPage,
          onRescanMedia: _scanForMedia,
          onOpenBackupRestore: _openBackupRestoreSheet,
          onCleanFilenames: _cleanMessyFilenames,
          onPlayItem: _playMedia,
          onToggleShowAllInLibrary: (val) async {
            setState(() => _showAllInLibrary = val);
            await widget.storage.saveShowAllInLibrary(val);
          },
          onLogout: () async {
            await _playbackController.stop();
            await widget.storage.clearAccount();
            if (mounted) widget.onAccountReset();
          },
        ),
        beginOffset: const Offset(0, 0.08),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final importedItems = _allDetectedMedia
        .where((e) => _importedPaths.contains(e.path))
        .toList();
    final importedByPath = {for (final m in importedItems) m.path: m};
    final recentlyPlayedItems = _recentPlayedPaths
        .map((p) => importedByPath[p])
        .whereType<MediaItem>()
        .take(10)
        .toList();
    final onRepeatItems = importedItems
        .where((m) => (_playCounts[m.path] ?? 0) > 0)
        .toList()
      ..sort(
        (a, b) =>
            (_playCounts[b.path] ?? 0).compareTo(_playCounts[a.path] ?? 0),
      );

    return ValueListenableBuilder<bool>(
      valueListenable: meloOledBlackNotifier,
      builder: (context, oled, _) {
        return Scaffold(
          backgroundColor: oled ? Colors.black : const Color(0xFF121212),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            PageView(
              controller: _tabPageController,
              onPageChanged: (idx) => setState(() => _tabIndex = idx),
              children: [
                HomeTab(
                  account: _account,
                  importedItems: importedItems,
                  recentlyPlayedItems: recentlyPlayedItems,
                  onRepeatItems: onRepeatItems.take(10).toList(),
                  playlists: _playlists,
                  likedPaths: _likedPaths,
                  controller: _playbackController,
                  onPlayItem: _playMedia,
                  onShufflePlayAll: _shufflePlayAll,
                  onToggleLike: _toggleLike,
                  onAddToPlaylist: (item) => _addMultipleToPlaylist([item]),
                  onRemoveFromHome: _removeFromImported,
                  onOpenAccount: _goToAccountTab,
                  onOpenMenu: _openMenu,
                  onOpenImporter: _openDetectedMediaPage,
                  onOpenPlaylist: _openPlaylistPage,
                  onOpenNowPlaying: _openNowPlaying,
                ),
                SearchTab(
                  mediaItems: importedItems,
                  allMedia: _allDetectedMedia,
                  playlists: _playlists,
                  artistImages: _artistImages,
                  likedPaths: _likedPaths,
                  onPlayItem: _playMedia,
                  onAddToPlaylist: (item) => _addMultipleToPlaylist([item]),
                  onOpenPlaylist: _openPlaylistPage,
                  onOpenArtistGroup: _openArtistDetailPage,
                ),
                LibraryTab(
                  account: _account,
                  allMedia: _allDetectedMedia,
                  importedMedia: importedItems,
                  playlists: _playlists,
                  likedPaths: _likedPaths,
                  playCounts: _playCounts,
                  showAllSongs: _showAllInLibrary,
                  onPlayItem: _playMedia,
                  onOpenLikedSongs: _openLikedSongsPage,
                  onOpenPlaylist: _openPlaylistPage,
                  onRenamePlaylist: _renamePlaylist,
                  onDeletePlaylist: _deletePlaylist,
                  onOpenGroup: _openGroupPage,
                  onCreatePlaylist: () => _createPlaylistDialog(),
                  onCreateAlbum: _createAlbumFlow,
                  onCreateCreator: _createCreatorFlow,
                  onOrganizePlaylists: _openOrganizePlaylistsSheet,
                  onCleanFilenames: _cleanMessyFilenames,
                  onAddToPlaylist: (item) => _addMultipleToPlaylist([item]),
                  onOpenAccount: _goToAccountTab,
                ),
                ViewAccountPage(
                  account: _account,
                  storage: widget.storage,
                  allMedia: importedItems.isNotEmpty
                      ? importedItems
                      : _allDetectedMedia,
                  playCounts: _playCounts,
                  playlistCount: _playlists.length,
                  artistImages: _artistImages,
                  isEmbeddedTab: true,
                  onAccountUpdated: (updated) {
                    if (mounted) setState(() => _account = updated);
                  },
                  onArtistImagesUpdated: (updated) {
                    if (mounted) setState(() => _artistImages = updated);
                  },
                  onPlayItem: _playMedia,
                  onOpenAnalytics: _openAnalyticsPage,
                  onOpenArtistPage: _openArtistDetailPage,
                  onOpenSettings: _openMenu,
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: MiniPlayerBar(
                controller: _playbackController,
                likedPaths: _likedPaths,
                onToggleLike: _toggleLike,
                onTapOpen: _openNowPlaying,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tabIndex,
        onTap: (idx) {
          setState(() => _tabIndex = idx);
          _tabPageController.animateToPage(
            idx,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
          );
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: oled ? Colors.black : const Color(0xFF121212),
        selectedItemColor: Colors.white,
        unselectedItemColor: const Color(0xFF8E8E8E),
        selectedFontSize: 11,
        unselectedFontSize: 11,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home_filled),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.search_rounded),
            label: 'Search',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.library_music_outlined),
            activeIcon: Icon(Icons.library_music_rounded),
            label: 'Your Library',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline_rounded),
            label: 'Account',
          ),
        ],
      ),
    );
      },
    );
  }
}
