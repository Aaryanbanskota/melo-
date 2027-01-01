import 'package:flutter/material.dart';
import '../../models/media_item.dart';
import '../../services/local_account_storage.dart';
import '../../services/theme_accent.dart';
import '../../widgets/media_artwork.dart';
import '../../widgets/playlist_collage.dart';
import '../../widgets/profile_avatar.dart';

/// Your Library tab with Smart Library Grouping (Playlists, Artists, Albums, Folders).
class LibraryTab extends StatefulWidget {
  const LibraryTab({
    super.key,
    required this.account,
    required this.allMedia,
    required this.importedMedia,
    required this.playlists,
    required this.likedPaths,
    this.playCounts = const {},
    required this.showAllSongs,
    required this.onPlayItem,
    required this.onOpenLikedSongs,
    required this.onOpenPlaylist,
    required this.onRenamePlaylist,
    required this.onDeletePlaylist,
    required this.onOpenGroup,
    required this.onCreatePlaylist,
    this.onCreateAlbum,
    this.onCreateCreator,
    this.onOrganizePlaylists,
    this.onCleanFilenames,
    required this.onAddToPlaylist,
    required this.onOpenAccount,
  });

  final LocalAccount account;
  final List<MediaItem> allMedia;
  final List<MediaItem> importedMedia;
  final List<MediaPlaylist> playlists;
  final Set<String> likedPaths;
  final Map<String, int> playCounts;
  final bool showAllSongs;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final VoidCallback onOpenLikedSongs;
  final void Function(MediaPlaylist playlist) onOpenPlaylist;
  final void Function(MediaPlaylist playlist) onRenamePlaylist;
  final void Function(MediaPlaylist playlist) onDeletePlaylist;
  final void Function(String title, List<MediaItem> items) onOpenGroup;
  final VoidCallback onCreatePlaylist;
  final VoidCallback? onCreateAlbum;
  final VoidCallback? onCreateCreator;
  final VoidCallback? onOrganizePlaylists;
  final VoidCallback? onCleanFilenames;
  final void Function(MediaItem item) onAddToPlaylist;
  final VoidCallback onOpenAccount;

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  String _groupMode = 'Playlists';

  Map<String, List<MediaItem>> _groupBy(String Function(MediaItem) keyFn) {
    final map = <String, List<MediaItem>>{};
    final source =
        widget.importedMedia.isNotEmpty ? widget.importedMedia : widget.allMedia;
    for (final item in source) {
      final k = keyFn(item);
      map.putIfAbsent(k, () => []).add(item);
    }
    return map;
  }

  void _openCreateMenuSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF282828),
                  child: Icon(Icons.queue_music_rounded, color: Colors.white),
                ),
                title: const Text(
                  'Create Playlist',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text(
                  'Build a playlist with songs or videos',
                  style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 12.5),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  widget.onCreatePlaylist();
                },
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF282828),
                  child: Icon(
                    Icons.create_new_folder_rounded,
                    color: Colors.white,
                  ),
                ),
                title: const Text(
                  'Organize Playlists',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text(
                  'Manage folders and pin your playlists',
                  style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 12.5),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  if (widget.onOrganizePlaylists != null) {
                    widget.onOrganizePlaylists!();
                  } else {
                    setState(() => _groupMode = 'Folders');
                  }
                },
              ),
              if (widget.onCreateAlbum != null)
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF282828),
                    child: Icon(Icons.album_rounded, color: Colors.white),
                  ),
                  title: const Text(
                    'Create Album',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: const Text(
                    'Create your own album and add songs to it',
                    style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 12.5),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    widget.onCreateAlbum!();
                  },
                ),
              if (widget.onCreateCreator != null)
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF282828),
                    child: Icon(
                      Icons.person_add_alt_1_rounded,
                      color: Colors.white,
                    ),
                  ),
                  title: const Text(
                    'Create Creator',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: const Text(
                    'Create an artist profile and assign songs',
                    style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 12.5),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    widget.onCreateCreator!();
                  },
                ),
              if (widget.onCleanFilenames != null)
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF282828),
                    child: Icon(
                      Icons.cleaning_services_rounded,
                      color: Colors.white,
                    ),
                  ),
                  title: const Text(
                    'Clean Song Titles',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: const Text(
                    'Strip clutter like YTDown, [HD], or underscores',
                    style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 12.5),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    widget.onCleanFilenames!();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openPlaylistSearch() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF161616),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        var query = '';
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final q = query.toLowerCase();
            final matches = widget.playlists
                .where((pl) => q.isEmpty || pl.name.toLowerCase().contains(q))
                .toList();
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.72,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: TextField(
                        autofocus: true,
                        onChanged: (v) =>
                            setModalState(() => query = v.trim()),
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Search your playlists...',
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
                      child: matches.isEmpty
                          ? const Center(
                              child: Text(
                                'No matching playlists found.',
                                style: TextStyle(color: Color(0xFF9E9E9E)),
                              ),
                            )
                          : ListView.builder(
                              itemCount: matches.length,
                              itemBuilder: (_, i) {
                                final pl = matches[i];
                                final plItems = widget.allMedia
                                    .where((m) => pl.itemPaths.contains(m.path))
                                    .toList();
                                return ListTile(
                                  leading: PlaylistCollage(
                                    items: plItems,
                                    customCoverPath: pl.customCoverPath,
                                    size: 48,
                                    borderRadius: 6,
                                  ),
                                  title: Text(
                                    pl.name,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Playlist • ${plItems.length} item${plItems.length == 1 ? '' : 's'}',
                                    style: const TextStyle(
                                      color: Color(0xFF9E9E9E),
                                    ),
                                  ),
                                  onTap: () {
                                    Navigator.of(ctx).pop();
                                    widget.onOpenPlaylist(pl);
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

  Map<String, List<MediaItem>> _smartMixes() {
    final source =
        widget.importedMedia.isNotEmpty ? widget.importedMedia : widget.allMedia;
    final recent = List<MediaItem>.from(source)
      ..sort((a, b) => b.modifiedMs.compareTo(a.modifiedMs));
    final mostPlayed = source
        .where((m) => (widget.playCounts[m.path] ?? 0) > 0)
        .toList()
      ..sort(
        (a, b) =>
            (widget.playCounts[b.path] ?? 0).compareTo(widget.playCounts[a.path] ?? 0),
      );
    final forgotten = source
        .where((m) => (widget.playCounts[m.path] ?? 0) == 0)
        .toList();
    return {
      'Recently Added': recent.take(25).toList(),
      'Most Played': mostPlayed.take(25).toList(),
      'Forgotten Favorites': forgotten.take(25).toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final likedItems = widget.importedMedia
        .where((e) => e.isAudio && widget.likedPaths.contains(e.path))
        .toList();

    final Map<String, List<MediaItem>>? grouped = switch (_groupMode) {
      'Smart Mixes' => _smartMixes(),
      'Artists' => _groupBy((e) => e.artist),
      'Albums' => _groupBy((e) => e.album),
      'Folders' => _groupBy((e) => e.folder),
      _ => null,
    };
    final groupEntries = grouped?.entries.toList() ?? const [];

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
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
                const Text(
                  'Your Library',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Search playlists',
                  onPressed: _openPlaylistSearch,
                  icon: const Icon(
                    Icons.search_rounded,
                    color: Colors.white,
                    size: 25,
                  ),
                ),
                IconButton(
                  tooltip: 'Create or organize',
                  onPressed: _openCreateMenuSheet,
                  icon: const Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: ValueListenableBuilder<Color>(
            valueListenable: meloAccentNotifier,
            builder: (_, accent, _) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: ['Playlists', 'Smart Mixes', 'Artists', 'Albums', 'Folders']
                    .map((tab) {
                  final selected = _groupMode == tab;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(tab),
                      selected: selected,
                      onSelected: (_) => setState(() => _groupMode = tab),
                      selectedColor: accent,
                      backgroundColor: const Color(0xFF282828),
                      labelStyle: TextStyle(
                        color: selected ? Colors.black : Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                      showCheckmark: false,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                        side: BorderSide.none,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
        if (grouped != null)
          groupEntries.isEmpty
              ? const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      'No media to group yet.',
                      style: TextStyle(color: Color(0xFF9E9E9E)),
                    ),
                  ),
                )
              : SliverList.builder(
                  itemCount: groupEntries.length,
                  itemBuilder: (_, index) {
                    final entry = groupEntries[index];
                    final icon = switch (_groupMode) {
                      'Smart Mixes' => Icons.auto_awesome_rounded,
                      'Artists' => Icons.person_rounded,
                      'Albums' => Icons.album_rounded,
                      _ => Icons.folder_rounded,
                    };
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFF282828),
                        child: Icon(icon, color: Colors.white),
                      ),
                      title: Text(
                        entry.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        '${entry.value.length} track${entry.value.length == 1 ? '' : 's'}',
                        style: const TextStyle(color: Color(0xFF9E9E9E)),
                      ),
                      onTap: () => widget.onOpenGroup(entry.key, entry.value),
                    );
                  },
                )
        else ...[
          SliverToBoxAdapter(
            child: ListTile(
              leading: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF450AF5), Color(0xFFC4EFD9)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: const Icon(Icons.favorite, color: Colors.white),
              ),
              title: const Text(
                'Liked Songs',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Row(
                children: [
                  const Icon(
                    Icons.push_pin_rounded,
                    size: 14,
                    color: Color(0xFF1DB954),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Playlist • ${likedItems.length} songs',
                    style: const TextStyle(color: Color(0xFF9E9E9E)),
                  ),
                ],
              ),
              onTap: widget.onOpenLikedSongs,
            ),
          ),
          SliverList.builder(
            itemCount: widget.playlists.length,
            itemBuilder: (context, index) {
              final pl = widget.playlists[index];
              final plItems = widget.allMedia
                  .where((m) => pl.itemPaths.contains(m.path))
                  .toList();
              return ListTile(
                leading: PlaylistCollage(
                  items: plItems,
                  customCoverPath: pl.customCoverPath,
                  size: 54,
                ),
                title: Text(
                  pl.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  'Playlist • ${plItems.length} songs',
                  style: const TextStyle(color: Color(0xFF9E9E9E)),
                ),
                onLongPress: () => _showPlaylistOptions(context, pl),
                onTap: () => widget.onOpenPlaylist(pl),
              );
            },
          ),
          if (widget.playlists.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                child: OutlinedButton.icon(
                  onPressed: widget.onCreatePlaylist,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Create your first playlist'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFF3E3E3E)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
          if (widget.showAllSongs && widget.importedMedia.isNotEmpty) ...[
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
                child: Text(
                  'All Imported Songs & Videos',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            SliverList.builder(
              itemCount: widget.importedMedia.length,
              itemBuilder: (context, index) {
                final item = widget.importedMedia[index];
                return ListTile(
                  leading: MediaArtwork(item: item, size: 50, borderRadius: 6),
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
                    tooltip: 'Add to playlist',
                    icon: const Icon(
                      Icons.add_circle_outline_rounded,
                      color: Color(0xFFBDBDBD),
                    ),
                    onPressed: () => widget.onAddToPlaylist(item),
                  ),
                  onTap: () => widget.onPlayItem(item, widget.importedMedia),
                );
              },
            ),
          ],
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 140)),
      ],
    );
  }

  void _showPlaylistOptions(BuildContext context, MediaPlaylist pl) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_rounded, color: Colors.white),
              title: const Text(
                'Rename Playlist',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                widget.onRenamePlaylist(pl);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.playlist_remove_rounded,
                color: Color(0xFFE57373),
              ),
              title: const Text(
                'Delete Playlist',
                style: TextStyle(color: Color(0xFFE57373)),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                widget.onDeletePlaylist(pl);
              },
            ),
          ],
        ),
      ),
    );
  }
}
