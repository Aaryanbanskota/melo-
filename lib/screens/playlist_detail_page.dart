import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/media_item.dart';
import '../services/playback_controller.dart';
import '../services/theme_accent.dart';
import '../widgets/media_artwork.dart';
import '../widgets/playlist_collage.dart';

/// Spotify-style Playlist / Liked Songs detail page with Add, Sort, Select,
/// Shuffle, Loop, Mixed Mode, 3-dots menu, and long-press actions.
class PlaylistDetailPage extends StatefulWidget {
  const PlaylistDetailPage({
    super.key,
    required this.title,
    required this.items,
    required this.allAvailableMedia,
    required this.controller,
    required this.isLikedPlaylist,
    required this.onPlayItem,
    required this.onAddItems,
    required this.onRemoveFromPlaylist,
    required this.onAddToAnotherPlaylist,
    required this.onExcludeItem,
    this.playlistId,
    this.customCoverPath,
    this.onRenamePlaylist,
    this.onUpdateCover,
    this.miniPlayer,
  });

  final String title;
  final List<MediaItem> items;
  final List<MediaItem> allAvailableMedia;
  final PlaybackController controller;
  final bool isLikedPlaylist;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final Future<void> Function(List<MediaItem> items) onAddItems;
  final Future<void> Function(MediaItem item) onRemoveFromPlaylist;
  final Future<void> Function(MediaItem item) onAddToAnotherPlaylist;
  final Future<void> Function(MediaItem item) onExcludeItem;
  final String? playlistId;
  final String? customCoverPath;
  final Future<void> Function(String newName)? onRenamePlaylist;
  final Future<void> Function(String? coverPath)? onUpdateCover;
  final Widget? miniPlayer;

  @override
  State<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends State<PlaylistDetailPage> {
  late List<MediaItem> _items;
  late String _title;
  String? _customCoverPath;
  String _sortMode = 'Recent';
  bool _selectMode = false;
  final Set<String> _selectedPaths = {};
  double _dx = 0;
  double _dy = 0;
  double _bannerPull = 0;

  @override
  void initState() {
    super.initState();
    _items = List<MediaItem>.from(widget.items);
    _title = widget.title;
    _customCoverPath = widget.customCoverPath;
  }

  Future<void> _openRenameDialog() async {
    if (widget.onRenamePlaylist == null) return;
    final ctrl = TextEditingController(text: _title);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF222222),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Edit Playlist Name',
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
              backgroundColor: const Color(0xFF1DB954),
              foregroundColor: Colors.black,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (newName == null || newName.isEmpty) return;
    await widget.onRenamePlaylist!(newName);
    if (mounted) setState(() => _title = newName);
  }

  Future<void> _openCoverEditor() async {
    if (widget.onUpdateCover == null) return;
    final result = await Navigator.of(context).push<_CoverEditResult>(
      MaterialPageRoute<_CoverEditResult>(
        builder: (_) => _PlaylistCoverEditorPage(
          items: _items,
          initialCoverPath: _customCoverPath,
          playlistId: widget.playlistId ?? _title,
        ),
      ),
    );
    if (result == null) return;
    await widget.onUpdateCover!(result.coverPath);
    if (mounted) {
      setState(() => _customCoverPath = result.coverPath);
    }
  }

  void _applySort(String mode) {
    setState(() {
      _sortMode = mode;
      if (mode == 'Title') {
        _items.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      } else if (mode == 'Artist') {
        _items.sort(
          (a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()),
        );
      } else {
        _items.sort((a, b) => b.modifiedMs.compareTo(a.modifiedMs));
      }
    });
  }

  Future<void> _openAddSongsSheet() async {
    final existing = _items.map((e) => e.path).toSet();
    final candidates = widget.allAvailableMedia
        .where((e) => !existing.contains(e.path))
        .toList();

    final picked = await showModalBottomSheet<List<MediaItem>>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      isScrollControlled: true,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 320),
        reverseDuration: Duration(milliseconds: 240),
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final chosen = <String>{};
        var sheetQuery = '';
        var typeFilter = 'All'; // 'All', 'Songs', 'Videos'
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filteredCandidates = candidates.where((e) {
              if (typeFilter == 'Songs' && !e.isAudio) return false;
              if (typeFilter == 'Videos' && !e.isVideo) return false;
              if (sheetQuery.isNotEmpty) {
                final q = sheetQuery.toLowerCase();
                return e.title.toLowerCase().contains(q) ||
                    e.artist.toLowerCase().contains(q) ||
                    e.album.toLowerCase().contains(q);
              }
              return true;
            }).toList();
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.75,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Add to $_title',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          ElevatedButton(
                            onPressed: chosen.isEmpty
                                ? null
                                : () {
                                    final result = candidates
                                        .where((e) => chosen.contains(e.path))
                                        .toList();
                                    Navigator.of(ctx).pop(result);
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1DB954),
                              foregroundColor: Colors.black,
                            ),
                            child: Text('Add (${chosen.length})'),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: TextField(
                        onChanged: (v) =>
                            setModalState(() => sheetQuery = v.trim()),
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: typeFilter == 'All'
                              ? 'Search detected songs or videos...'
                              : 'Search $typeFilter only...',
                          hintStyle: const TextStyle(color: Color(0xFF8E8E8E)),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF8E8E8E),
                          ),
                          suffixIcon: PopupMenuButton<String>(
                            tooltip: 'Filter Songs or Videos',
                            color: const Color(0xFF282828),
                            initialValue: typeFilter,
                            onSelected: (val) =>
                                setModalState(() => typeFilter = val),
                            icon: Icon(
                              Icons.tune_rounded,
                              color: typeFilter == 'All'
                                  ? const Color(0xFFBDBDBD)
                                  : const Color(0xFF1DB954),
                            ),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'All',
                                child: Text(
                                  'All Media',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'Songs',
                                child: Text(
                                  'Songs Only',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'Videos',
                                child: Text(
                                  'Videos Only',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                          filled: true,
                          fillColor: const Color(0xFF2A2A2A),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: filteredCandidates.isEmpty
                          ? const Center(
                              child: Text(
                                'No matching songs found.',
                                style: TextStyle(color: Color(0xFF9E9E9E)),
                              ),
                            )
                          : ListView.builder(
                              itemCount: filteredCandidates.length,
                              itemBuilder: (_, i) {
                                final item = filteredCandidates[i];
                                final checked = chosen.contains(item.path);
                                return CheckboxListTile(
                                  value: checked,
                                  activeColor: const Color(0xFF1DB954),
                                  checkColor: Colors.black,
                                  secondary: MediaArtwork(
                                    item: item,
                                    size: 42,
                                    borderRadius: 6,
                                  ),
                                  title: Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                  subtitle: Text(
                                    item.artist,
                                    style: const TextStyle(
                                      color: Color(0xFF9E9E9E),
                                    ),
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

    if (picked != null && picked.isNotEmpty) {
      await widget.onAddItems(picked);
      if (mounted) {
        setState(() => _items = [...picked, ..._items]);
      }
    }
  }

  void _openQueueSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      builder: (ctx) => SafeArea(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (_, _) {
            final q = widget.controller.queue;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Text(
                        'Play Queue',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${q.length} items',
                        style: const TextStyle(color: Color(0xFF9E9E9E)),
                      ),
                    ],
                  ),
                ),
                if (q.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Queue is empty.',
                      style: TextStyle(color: Color(0xFF9E9E9E)),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: q.length,
                      itemBuilder: (_, i) {
                        final item = q[i];
                        final isCurrent =
                            widget.controller.currentItem?.path == item.path;
                        return ListTile(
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
                              color: isCurrent
                                  ? const Color(0xFF1DB954)
                                  : Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            item.artist,
                            style: const TextStyle(color: Color(0xFF9E9E9E)),
                          ),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            widget.onPlayItem(item, q);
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
    );
  }

  void _showSongOptions(MediaItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: MediaArtwork(item: item, size: 46, borderRadius: 6),
                title: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  item.artist,
                  style: const TextStyle(color: Color(0xFF9E9E9E)),
                ),
              ),
              const Divider(color: Color(0xFF2E2E2E)),
              _OptionTile(
                icon: Icons.ios_share_rounded,
                label: 'Share this song',
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await Clipboard.setData(ClipboardData(text: item.path));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Copied path for "${item.title}"'),
                      ),
                    );
                  }
                },
              ),
              _OptionTile(
                icon: Icons.playlist_add_rounded,
                label: 'Add to another playlist',
                onTap: () {
                  Navigator.of(ctx).pop();
                  widget.onAddToAnotherPlaylist(item);
                },
              ),
              _OptionTile(
                icon: Icons.playlist_remove_rounded,
                label: 'Remove from this playlist',
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await widget.onRemoveFromPlaylist(item);
                  if (mounted) {
                    setState(() => _items.removeWhere((e) => e.path == item.path));
                  }
                },
              ),
              _OptionTile(
                icon: Icons.add_to_queue_rounded,
                label: 'Add to queue',
                onTap: () {
                  Navigator.of(ctx).pop();
                  widget.controller.addToQueue(item);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Added "${item.title}" to queue')),
                  );
                },
              ),
              _OptionTile(
                icon: Icons.queue_music_rounded,
                label: 'Go to queue',
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openQueueSheet();
                },
              ),
              _OptionTile(
                icon: Icons.album_rounded,
                label: 'Go to album / artist (${item.artist})',
                onTap: () {
                  Navigator.of(ctx).pop();
                  final byArtist = _items
                      .where((e) => e.artist == item.artist)
                      .toList();
                  if (byArtist.isNotEmpty) {
                    widget.onPlayItem(byArtist.first, byArtist);
                  }
                },
              ),
              _OptionTile(
                icon: Icons.visibility_off_outlined,
                label: 'Exclude',
                iconColor: const Color(0xFFE57373),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await widget.onExcludeItem(item);
                  if (mounted) {
                    setState(() => _items.removeWhere((e) => e.path == item.path));
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: (d) {
        if (d.delta.dx > 0 || _dx > 0) {
          setState(() => _dx = (_dx + d.delta.dx).clamp(0.0, 420.0));
        }
      },
      onHorizontalDragEnd: (d) {
        if (_dx > 100 || (d.primaryVelocity ?? 0) > 450) {
          Navigator.of(context).pop();
        } else {
          setState(() => _dx = 0);
        }
      },
      onVerticalDragUpdate: (d) {
        if (d.delta.dy > 0 || _dy > 0) {
          setState(() => _dy = (_dy + d.delta.dy).clamp(0.0, 420.0));
        }
      },
      onVerticalDragEnd: (d) {
        if (_dy > 110 || (d.primaryVelocity ?? 0) > 500) {
          Navigator.of(context).pop();
        } else {
          setState(() => _dy = 0);
        }
      },
      child: AnimatedContainer(
        duration: (_dx == 0 && _dy == 0)
            ? const Duration(milliseconds: 220)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(_dx, _dy, 0),
        child: Scaffold(
          backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1A2E),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          _title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (widget.onRenamePlaylist != null || widget.onUpdateCover != null)
            PopupMenuButton<String>(
              color: const Color(0xFF282828),
              icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
              onSelected: (val) {
                if (val == 'rename') _openRenameDialog();
                if (val == 'cover') _openCoverEditor();
              },
              itemBuilder: (_) => [
                if (widget.onRenamePlaylist != null)
                  const PopupMenuItem(
                    value: 'rename',
                    child: Text(
                      'Edit playlist name',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                if (widget.onUpdateCover != null)
                  const PopupMenuItem(
                    value: 'cover',
                    child: Text(
                      'Change cover / banner',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
              ],
            ),
          if (_selectMode && _selectedPaths.isNotEmpty)
            IconButton(
              tooltip: 'Remove selected',
              icon: const Icon(
                Icons.playlist_remove_rounded,
                color: Color(0xFFE57373),
              ),
              onPressed: () async {
                final toRemove = _items
                    .where((e) => _selectedPaths.contains(e.path))
                    .toList();
                for (final it in toRemove) {
                  await widget.onRemoveFromPlaylist(it);
                }
                if (mounted) {
                  setState(() {
                    _items.removeWhere((e) => _selectedPaths.contains(e.path));
                    _selectedPaths.clear();
                    _selectMode = false;
                  });
                }
              },
            ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragUpdate: widget.onUpdateCover == null
                  ? null
                  : (d) {
                      if (d.delta.dy > 0 || _bannerPull > 0) {
                        setState(() {
                          _bannerPull =
                              (_bannerPull + d.delta.dy * 0.65).clamp(0.0, 90.0);
                        });
                      }
                    },
              onVerticalDragEnd: widget.onUpdateCover == null
                  ? null
                  : (d) {
                      final vel = d.primaryVelocity ?? 0;
                      final shouldOpen = _bannerPull > 40 || vel > 320;
                      setState(() => _bannerPull = 0);
                      if (shouldOpen) _openCoverEditor();
                    },
              child: AnimatedContainer(
                duration: _bannerPull == 0
                    ? const Duration(milliseconds: 200)
                    : Duration.zero,
                curve: Curves.easeOutCubic,
                transformAlignment: Alignment.topCenter,
                transform: Matrix4.diagonal3Values(
                  1.0 + (_bannerPull / 900),
                  1.0 + (_bannerPull / 260),
                  1.0,
                ),
                padding: EdgeInsets.fromLTRB(
                  20,
                  12 + (_bannerPull * 0.25),
                  20,
                  18,
                ),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF1A1A2E), Color(0xFF121212)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: widget.onUpdateCover != null
                            ? _openCoverEditor
                            : null,
                        child: PlaylistCollage(
                          items: _items,
                          customCoverPath: _customCoverPath,
                          size: 168,
                          borderRadius: 12,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (widget.onRenamePlaylist != null)
                        IconButton(
                          tooltip: 'Edit playlist name',
                          onPressed: _openRenameDialog,
                          icon: const Icon(
                            Icons.edit_outlined,
                            color: Color(0xFFBDBDBD),
                            size: 20,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_items.length} song${_items.length == 1 ? '' : 's'}',
                    style: const TextStyle(
                      color: Color(0xFFBDBDBD),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ListenableBuilder(
                    listenable: widget.controller,
                    builder: (_, _) {
                      return Row(
                        children: [
                          IconButton(
                            tooltip: 'Play randomly (Shuffle)',
                            onPressed: widget.controller.toggleShuffle,
                            icon: Icon(
                              Icons.shuffle_rounded,
                              color: widget.controller.shuffle
                                  ? const Color(0xFF1DB954)
                                  : const Color(0xFFBDBDBD),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Play in loop',
                            onPressed: widget.controller.cycleRepeatMode,
                            icon: Icon(
                              widget.controller.repeatMode == MeloRepeatMode.one
                                  ? Icons.repeat_one_rounded
                                  : Icons.repeat_rounded,
                              color: widget.controller.repeatMode !=
                                      MeloRepeatMode.off
                                  ? const Color(0xFF1DB954)
                                  : const Color(0xFFBDBDBD),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Mixed mode',
                            onPressed: widget.controller.toggleMixedMode,
                            icon: Icon(
                              Icons.auto_awesome_rounded,
                              color: widget.controller.mixedMode
                                  ? const Color(0xFF1DB954)
                                  : const Color(0xFFBDBDBD),
                            ),
                          ),
                          const Spacer(),
                          ValueListenableBuilder<Color>(
                            valueListenable: meloAccentNotifier,
                            builder: (_, accent, _) => FloatingActionButton(
                              heroTag: 'playlist_play_fab',
                              backgroundColor: accent,
                              foregroundColor: Colors.black,
                              onPressed: _items.isEmpty
                                  ? null
                                  : () => widget.onPlayItem(_items.first, _items),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                size: 32,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _ActionPill(
                        icon: Icons.add_rounded,
                        label: 'Add',
                        onTap: _openAddSongsSheet,
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        color: const Color(0xFF282828),
                        onSelected: _applySort,
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'Recent',
                            child: Text(
                              'Sort by Recent',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'Title',
                            child: Text(
                              'Sort by Title',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'Artist',
                            child: Text(
                              'Sort by Artist',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                        child: _ActionPill(
                          icon: Icons.sort_rounded,
                          label: 'Sort ($_sortMode)',
                          onTap: null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _ActionPill(
                        icon: _selectMode
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        label: _selectMode ? 'Done' : 'Select',
                        onTap: () => setState(() {
                          _selectMode = !_selectMode;
                          if (!_selectMode) _selectedPaths.clear();
                        }),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ),
          ),
          if (_items.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'No songs yet. Tap Add to put songs in this list.',
                  style: TextStyle(color: Color(0xFF9E9E9E)),
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final item = _items[index];
                final selected = _selectedPaths.contains(item.path);
                return ListTile(
                  leading: _selectMode
                      ? Checkbox(
                          value: selected,
                          activeColor: const Color(0xFF1DB954),
                          checkColor: Colors.black,
                          onChanged: (v) {
                            setState(() {
                              if (v == true) {
                                _selectedPaths.add(item.path);
                              } else {
                                _selectedPaths.remove(item.path);
                              }
                            });
                          },
                        )
                      : MediaArtwork(item: item, size: 48, borderRadius: 6),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${item.isVideo ? "Video" : "Song"} • ${item.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF9E9E9E)),
                  ),
                  trailing: IconButton(
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: Color(0xFFBDBDBD),
                    ),
                    onPressed: () => _showSongOptions(item),
                  ),
                  onLongPress: () => _showSongOptions(item),
                  onTap: () {
                    if (_selectMode) {
                      setState(() {
                        if (selected) {
                          _selectedPaths.remove(item.path);
                        } else {
                          _selectedPaths.add(item.path);
                        }
                      });
                    } else {
                      widget.onPlayItem(item, _items);
                    }
                  },
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
      bottomNavigationBar: widget.miniPlayer,
        ),
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF282828),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return onTap != null
        ? InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: child,
          )
        : child;
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: iconColor),
      title: Text(label, style: const TextStyle(color: Colors.white)),
      onTap: onTap,
    );
  }
}

class _CoverEditResult {
  const _CoverEditResult(this.coverPath);
  final String? coverPath;
}

class _PlaylistCoverEditorPage extends StatefulWidget {
  const _PlaylistCoverEditorPage({
    required this.items,
    required this.initialCoverPath,
    required this.playlistId,
  });

  final List<MediaItem> items;
  final String? initialCoverPath;
  final String playlistId;

  @override
  State<_PlaylistCoverEditorPage> createState() =>
      _PlaylistCoverEditorPageState();
}

class _PlaylistCoverEditorPageState extends State<_PlaylistCoverEditorPage> {
  String? _coverPath;
  double _dy = 0;

  @override
  void initState() {
    super.initState();
    _coverPath = widget.initialCoverPath;
  }

  Future<void> _pickCoverImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 88,
      );
      if (picked == null || picked.path.isEmpty) return;

      var savedPath = picked.path;
      try {
        final appDir = await getApplicationSupportDirectory();
        final ext = picked.path.contains('.')
            ? picked.path.substring(picked.path.lastIndexOf('.'))
            : '.png';
        final safeId = widget.playlistId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
        final target = File(
          '${appDir.path}/playlist_cover_${safeId}_${DateTime.now().millisecondsSinceEpoch}$ext',
        );
        await File(picked.path).copy(target.path);
        savedPath = target.path;
      } catch (_) {}

      if (mounted) {
        setState(() => _coverPath = savedPath);
        Navigator.of(context).pop(_CoverEditResult(savedPath));
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (d) {
        setState(() {
          _dy = (_dy + d.delta.dy).clamp(-280.0, 280.0);
        });
      },
      onVerticalDragEnd: (d) {
        final vel = d.primaryVelocity ?? 0;
        if (_dy.abs() > 80 || vel.abs() > 450) {
          Navigator.of(context).pop(_CoverEditResult(_coverPath));
        } else {
          setState(() => _dy = 0);
        }
      },
      child: AnimatedContainer(
        duration:
            _dy == 0 ? const Duration(milliseconds: 200) : Duration.zero,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _dy, 0),
        child: Scaffold(
          body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF5D462F),
              Color(0xFF2B2118),
              Color(0xFF121212),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () =>
                      Navigator.of(context).pop(_CoverEditResult(_coverPath)),
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
              const Spacer(),
              PlaylistCollage(
                items: widget.items,
                customCoverPath: _coverPath,
                size: 250,
                borderRadius: 6,
              ),
              const SizedBox(height: 40),
              ElevatedButton(
                onPressed: () =>
                    Navigator.of(context).pop(const _CoverEditResult(null)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF121212),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 15,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: const Text(
                  'Create cover art',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _pickCoverImage,
                child: const Text(
                  'Change cover image',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
      ),
        ),
      ),
    );
  }
}
