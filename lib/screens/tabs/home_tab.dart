import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/media_item.dart';
import '../../services/local_account_storage.dart';
import '../../services/playback_controller.dart';
import '../../services/theme_accent.dart';
import '../../widgets/media_artwork.dart';
import '../../widgets/mini_equalizer.dart';
import '../../widgets/playlist_collage.dart';
import '../../widgets/profile_avatar.dart';

/// Home tab with working Songs/Videos/Playlists filter pills,
/// long-press song actions, and a quick-access active playback banner.
class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    required this.account,
    required this.importedItems,
    required this.recentlyPlayedItems,
    required this.onRepeatItems,
    required this.playlists,
    required this.likedPaths,
    required this.controller,
    required this.onPlayItem,
    required this.onShufflePlayAll,
    required this.onToggleLike,
    required this.onAddToPlaylist,
    required this.onRemoveFromHome,
    required this.onOpenAccount,
    required this.onOpenMenu,
    required this.onOpenImporter,
    required this.onOpenPlaylist,
    required this.onOpenNowPlaying,
  });

  final LocalAccount account;
  final List<MediaItem> importedItems;
  final List<MediaItem> recentlyPlayedItems;
  final List<MediaItem> onRepeatItems;
  final List<MediaPlaylist> playlists;
  final Set<String> likedPaths;
  final PlaybackController controller;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final VoidCallback onShufflePlayAll;
  final void Function(MediaItem item) onToggleLike;
  final void Function(MediaItem item) onAddToPlaylist;
  final Future<void> Function(MediaItem item) onRemoveFromHome;
  final VoidCallback onOpenAccount;
  final VoidCallback onOpenMenu;
  final VoidCallback onOpenImporter;
  final void Function(MediaPlaylist playlist) onOpenPlaylist;
  final VoidCallback onOpenNowPlaying;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  String _activeFilter = 'All';

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _toggleFilter(String filter) {
    setState(() {
      _activeFilter = _activeFilter == filter ? 'All' : filter;
    });
  }

  void _showItemLongPressMenu(MediaItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      builder: (ctx) => SafeArea(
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
            ListTile(
              leading: const Icon(Icons.ios_share_rounded, color: Colors.white),
              title: const Text('Share', style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.of(ctx).pop();
                await Clipboard.setData(ClipboardData(text: item.path));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Copied path for "${item.title}"')),
                  );
                }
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
                Icons.playlist_remove_rounded,
                color: Color(0xFFE57373),
              ),
              title: const Text(
                'Remove from Home',
                style: TextStyle(color: Color(0xFFE57373)),
              ),
              onTap: () async {
                Navigator.of(ctx).pop();
                await widget.onRemoveFromHome(item);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final songs = widget.importedItems.where((e) => e.isAudio).toList();
    final videos = widget.importedItems.where((e) => e.isVideo).toList();

    final visibleItems = switch (_activeFilter) {
      'Songs' => songs,
      'Videos' => videos,
      _ => widget.importedItems,
    };
    final recent = visibleItems.take(10).toList();

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            child: Row(
              children: [
                GestureDetector(
                  onTap: widget.onOpenAccount,
                  child: ProfileAvatar(
                    imagePath: widget.account.profileImagePath,
                    size: 36,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${_greeting()}, ${widget.account.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: widget.controller,
                  builder: (_, _) {
                    final active = widget.controller.currentItem;
                    if (active == null) return const SizedBox.shrink();
                    return IconButton(
                      tooltip: 'Quick Player Controls',
                      onPressed: widget.onOpenNowPlaying,
                      icon: ValueListenableBuilder<Color>(
                        valueListenable: meloAccentNotifier,
                        builder: (_, accent, _) => Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accent,
                          ),
                          child: Icon(
                            widget.controller.isPlaying
                                ? Icons.graphic_eq_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.black,
                            size: 16,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Account & Settings',
                  onPressed: widget.onOpenMenu,
                  icon: const Icon(Icons.settings_outlined, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Row(
              children: [
                _FilterChipPill(
                  icon: Icons.music_note_rounded,
                  label: '${songs.length} Songs',
                  selected: _activeFilter == 'Songs',
                  onTap: () => _toggleFilter('Songs'),
                ),
                const SizedBox(width: 8),
                _FilterChipPill(
                  icon: Icons.videocam_rounded,
                  label: '${videos.length} Videos',
                  selected: _activeFilter == 'Videos',
                  onTap: () => _toggleFilter('Videos'),
                ),
                const SizedBox(width: 8),
                _FilterChipPill(
                  icon: Icons.queue_music_rounded,
                  label: '${widget.playlists.length} Playlists',
                  selected: _activeFilter == 'Playlists',
                  onTap: () => _toggleFilter('Playlists'),
                ),
                if (widget.importedItems.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  _FilterChipPill(
                    icon: Icons.shuffle_rounded,
                    label: 'Shuffle All',
                    selected: true,
                    onTap: widget.onShufflePlayAll,
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_activeFilter == 'Playlists')
          widget.playlists.isEmpty
              ? const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      'No playlists yet. Create one in Your Library!',
                      style: TextStyle(color: Color(0xFF9E9E9E)),
                    ),
                  ),
                )
              : SliverList.builder(
                  itemCount: widget.playlists.length,
                  itemBuilder: (context, index) {
                    final pl = widget.playlists[index];
                    return ListTile(
                      leading: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: const Color(0xFF282828),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.queue_music_rounded,
                          color: Colors.white,
                        ),
                      ),
                      title: Text(
                        pl.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        '${pl.itemPaths.length} songs',
                        style: const TextStyle(color: Color(0xFF9E9E9E)),
                      ),
                      onTap: () => widget.onOpenPlaylist(pl),
                    );
                  },
                )
        else if (visibleItems.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.library_music_outlined,
                      size: 56,
                      color: Color(0xFF7A7A7A),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _activeFilter == 'All'
                          ? 'No songs imported yet'
                          : 'No imported $_activeFilter yet',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Select the songs or videos you want to import to your Home screen.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 13),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton.icon(
                      onPressed: widget.onOpenImporter,
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('Import Media'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1DB954),
                        foregroundColor: Colors.black,
                        textStyle: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else ...[
          // 2x2 matrix quick-pick grid (4 items max: recently played first, 2 per row)
          Builder(
            builder: (context) {
              final recentFiltered = widget.recentlyPlayedItems.where((m) {
                if (_activeFilter == 'Songs') return m.isAudio;
                if (_activeFilter == 'Videos') return m.isVideo;
                return true;
              }).toList();
              final matrixItems = <MediaItem>[...recentFiltered.take(4)];
              if (matrixItems.length < 4) {
                for (final v in visibleItems) {
                  if (matrixItems.length >= 4) break;
                  if (!matrixItems.any((e) => e.path == v.path)) {
                    matrixItems.add(v);
                  }
                }
              }
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    mainAxisExtent: 56,
                  ),
                  itemCount: matrixItems.length,
                  itemBuilder: (context, index) {
                    final item = matrixItems[index];
                    return ListenableBuilder(
                      listenable: widget.controller,
                      builder: (context, _) {
                        final isCurrent =
                            widget.controller.currentItem?.path == item.path;
                        final isPlayingNow =
                            isCurrent && widget.controller.isPlaying;
                        final accent = meloAccentNotifier.value;
                        return Material(
                          color: isCurrent
                              ? const Color(0xFF2D2D2D)
                              : const Color(0xFF242424),
                          borderRadius: BorderRadius.circular(6),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => widget.onPlayItem(item, matrixItems),
                            onLongPress: () => _showItemLongPressMenu(item),
                            child: Row(
                              children: [
                                Stack(
                                  children: [
                                    MediaArtwork(
                                      item: item,
                                      size: 56,
                                      borderRadius: 0,
                                    ),
                                    if (isCurrent)
                                      Positioned(
                                        right: 4,
                                        bottom: 4,
                                        child: Container(
                                          padding: const EdgeInsets.all(3),
                                          decoration: BoxDecoration(
                                            color: Colors.black
                                                .withValues(alpha: 0.72),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: MiniEqualizer(
                                            isPlaying: isPlayingNow,
                                            color: accent,
                                            size: 13,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: Text(
                                      item.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: isCurrent ? accent : Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                if (isCurrent)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: MiniEqualizer(
                                      isPlaying: isPlayingNow,
                                      color: accent,
                                      size: 14,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              );
            },
          ),
          if (widget.onRepeatItems.isNotEmpty && _activeFilter == 'All')
            _buildCarouselSection(
              title: 'Mostly Listened',
              items: widget.onRepeatItems,
              fullQueue: widget.onRepeatItems,
            ),
          if (widget.playlists.isNotEmpty && _activeFilter == 'All')
            _buildPlaylistsCarouselSection(),
          if (widget.recentlyPlayedItems.isNotEmpty && _activeFilter == 'All')
            _buildCarouselSection(
              title: 'Recent',
              items: widget.recentlyPlayedItems,
              fullQueue: widget.recentlyPlayedItems,
            ),
          if (widget.onRepeatItems.isNotEmpty && _activeFilter == 'All')
            _buildCarouselSection(
              title: 'On Repeat',
              items: widget.onRepeatItems,
              fullQueue: widget.onRepeatItems,
            ),
          _buildCarouselSection(
            title: _activeFilter == 'All'
                ? 'Recently added'
                : 'Recently added $_activeFilter',
            items: recent,
            fullQueue: visibleItems,
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
              child: Row(
                children: [
                  Text(
                    _activeFilter == 'All'
                        ? 'Your Home Media'
                        : 'Your $_activeFilter',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: widget.onOpenImporter,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Import'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF1DB954),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverList.builder(
            itemCount: visibleItems.length,
            itemBuilder: (context, index) {
              final item = visibleItems[index];
              final isLiked = widget.likedPaths.contains(item.path);
              return ListenableBuilder(
                listenable: widget.controller,
                builder: (_, _) {
                  final isCurrent =
                      widget.controller.currentItem?.path == item.path;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    leading: MediaArtwork(item: item, size: 50, borderRadius: 6),
                    title: Row(
                      children: [
                        if (isCurrent) ...[
                          MiniEqualizer(
                            isPlaying: widget.controller.isPlaying,
                            size: 15,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isCurrent
                                  ? const Color(0xFF1DB954)
                                  : Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      '${item.isVideo ? "Video" : "Song"} • ${item.artist}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF9E9E9E),
                        fontSize: 13,
                      ),
                    ),
                    trailing: IconButton(
                      onPressed: () => widget.onToggleLike(item),
                      icon: Icon(
                        isLiked ? Icons.favorite : Icons.favorite_border,
                        color: isLiked
                            ? const Color(0xFF1DB954)
                            : const Color(0xFF9E9E9E),
                        size: 22,
                      ),
                    ),
                    onLongPress: () => _showItemLongPressMenu(item),
                    onTap: () => widget.onPlayItem(item, visibleItems),
                  );
                },
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 140)),
        ],
      ],
    );
  }

  Widget _buildPlaylistsCarouselSection() {
    final itemByPath = {for (final m in widget.importedItems) m.path: m};
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Text(
              'Your Playlists',
              style: TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          SizedBox(
            height: 184,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: widget.playlists.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final pl = widget.playlists[index];
                final plItems = pl.itemPaths
                    .map((p) => itemByPath[p])
                    .whereType<MediaItem>()
                    .toList();
                return GestureDetector(
                  onTap: () => widget.onOpenPlaylist(pl),
                  child: SizedBox(
                    width: 132,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PlaylistCollage(
                          items: plItems,
                          customCoverPath: pl.customCoverPath,
                          size: 132,
                          borderRadius: 10,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          pl.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${pl.itemPaths.length} item${pl.itemPaths.length == 1 ? '' : 's'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF9E9E9E),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCarouselSection({
    required String title,
    required List<MediaItem> items,
    required List<MediaItem> fullQueue,
  }) {
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          SizedBox(
            height: 178,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final item = items[index];
                return GestureDetector(
                  onLongPress: () => _showItemLongPressMenu(item),
                  onTap: () => widget.onPlayItem(item, fullQueue),
                  child: SizedBox(
                    width: 132,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MediaArtwork(
                          item: item,
                          size: 132,
                          borderRadius: 8,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          item.isVideo
                              ? 'Video • ${item.extension.toUpperCase()}'
                              : item.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF9E9E9E),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: meloAccentNotifier,
      builder: (_, accent, _) => InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? accent : const Color(0xFF282828),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? Colors.black : Colors.white,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.black : Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
