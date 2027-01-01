import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/media_item.dart';
import '../widgets/media_artwork.dart';

/// Displays all auto-detected songs and videos on the device.
/// Supports search, todo-style multi-selection, preview playback, liking (pinned to top), and double-tap import.
class DetectedMediaPage extends StatefulWidget {
  const DetectedMediaPage({
    super.key,
    required this.allMedia,
    required this.importedPaths,
    this.importedPathsNotifier,
    this.likedPathsNotifier,
    this.onToggleLike,
    required this.onImportItems,
    required this.onAddToPlaylist,
    required this.onPlayItem,
    this.onExitStopPreview,
    this.miniPlayer,
  });

  final List<MediaItem> allMedia;
  final Set<String> importedPaths;
  final ValueListenable<Set<String>>? importedPathsNotifier;
  final ValueListenable<Set<String>>? likedPathsNotifier;
  final void Function(MediaItem item)? onToggleLike;
  final Future<void> Function(List<MediaItem> items) onImportItems;
  final Future<void> Function(List<MediaItem> items) onAddToPlaylist;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final VoidCallback? onExitStopPreview;
  final Widget? miniPlayer;

  @override
  State<DetectedMediaPage> createState() => _DetectedMediaPageState();
}

class _DetectedMediaPageState extends State<DetectedMediaPage> {
  final Set<String> _selectedPaths = {};
  final TextEditingController _searchCtrl = TextEditingController();
  late final ValueNotifier<Set<String>> _fallbackLikedNotifier =
      ValueNotifier<Set<String>>(const {});
  late final ValueNotifier<Set<String>> _fallbackImportedNotifier =
      ValueNotifier<Set<String>>(widget.importedPaths);
  String _filter = 'All';
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    _fallbackLikedNotifier.dispose();
    _fallbackImportedNotifier.dispose();
    widget.onExitStopPreview?.call();
    super.dispose();
  }

  List<MediaItem> _filtered(Set<String> liked, Set<String> importedSet) {
    final list = widget.allMedia.where((item) {
      if (importedSet.contains(item.path)) return false;
      if (_filter == 'Songs' && !item.isAudio) return false;
      if (_filter == 'Videos' && !item.isVideo) return false;
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        return item.title.toLowerCase().contains(q) ||
            item.artist.toLowerCase().contains(q) ||
            item.album.toLowerCase().contains(q);
      }
      return true;
    }).toList();
    // Keep liked items on top of unliked items
    if (liked.isNotEmpty) {
      list.sort((a, b) {
        final aLiked = liked.contains(a.path) ? 1 : 0;
        final bLiked = liked.contains(b.path) ? 1 : 0;
        return bLiked.compareTo(aLiked);
      });
    }
    return list;
  }

  Future<void> _handleDoubleTap(MediaItem item) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF222222),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MediaArtwork(item: item, size: 120, borderRadius: 12),
            const SizedBox(height: 16),
            Text(
              item.isVideo
                  ? 'Do you want to add this video?'
                  : 'Do you want to add this song?',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFBDBDBD), fontSize: 14),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF9E9E9E)),
            ),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop('without_playlist'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF4A4A4A)),
            ),
            child: const Text('Without Playlist'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop('playlist'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1DB954),
              foregroundColor: Colors.black,
            ),
            child: const Text(
              'Add to Playlist',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (choice == 'without_playlist') {
      await widget.onImportItems([item]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Imported "${item.title}" to Home')),
        );
      }
    } else if (choice == 'playlist') {
      await widget.onImportItems([item]);
      await widget.onAddToPlaylist([item]);
    }
  }

  Future<void> _importSelected() async {
    final chosen = widget.allMedia
        .where((e) => _selectedPaths.contains(e.path))
        .toList();
    if (chosen.isEmpty) return;
    await widget.onImportItems(chosen);
    if (!mounted) return;
    setState(() => _selectedPaths.clear());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Imported ${chosen.length} item${chosen.length == 1 ? '' : 's'} to Home',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final likedListenable =
        widget.likedPathsNotifier ?? _fallbackLikedNotifier;
    final importedListenable =
        widget.importedPathsNotifier ?? _fallbackImportedNotifier;

    return ValueListenableBuilder<Set<String>>(
      valueListenable: likedListenable,
      builder: (context, liked, _) => ValueListenableBuilder<Set<String>>(
        valueListenable: importedListenable,
        builder: (context, importedSet, _) {
          final items = _filtered(liked, importedSet);
          final likedUnimported = widget.allMedia
              .where(
                (e) => liked.contains(e.path) && !importedSet.contains(e.path),
              )
              .toList();

          return Scaffold(
            backgroundColor: const Color(0xFF121212),
            appBar: AppBar(
              backgroundColor: const Color(0xFF121212),
              foregroundColor: Colors.white,
              title: const Text(
                'All Detected Media',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              actions: [
                if (likedUnimported.isNotEmpty)
                  IconButton(
                    tooltip: 'Import Liked (${likedUnimported.length})',
                    onPressed: () async {
                      await widget.onImportItems(likedUnimported);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Imported ${likedUnimported.length} liked item${likedUnimported.length == 1 ? '' : 's'} to Home',
                            ),
                          ),
                        );
                      }
                    },
                    icon: Badge(
                      label: Text('${likedUnimported.length}'),
                      backgroundColor: const Color(0xFF1DB954),
                      textColor: Colors.black,
                      child: const Icon(
                        Icons.download_done_rounded,
                        color: Color(0xFF1DB954),
                      ),
                    ),
                  ),
                if (_selectedPaths.isNotEmpty)
                  TextButton(
                    onPressed: _importSelected,
                    child: Text(
                      'Import (${_selectedPaths.length})',
                      style: const TextStyle(
                        color: Color(0xFF1DB954),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v.trim()),
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Search detected songs, artists, or videos...',
                hintStyle: const TextStyle(color: Color(0xFF8E8E8E)),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: Color(0xFF8E8E8E),
                ),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Color(0xFF8E8E8E),
                        ),
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFF222222),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: ['All', 'Songs', 'Videos'].map((chip) {
                final selected = _filter == chip;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(chip),
                    selected: selected,
                    onSelected: (_) => setState(() => _filter = chip),
                    selectedColor: Colors.white,
                    backgroundColor: const Color(0xFF282828),
                    labelStyle: TextStyle(
                      color: selected ? const Color(0xFF121212) : Colors.white,
                      fontWeight: FontWeight.w600,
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
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Tip: Tick boxes to bulk import, or double-tap any item.',
                style: TextStyle(color: Color(0xFF8E8E8E), fontSize: 12),
              ),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: Text(
                      'No detected media in this category.',
                      style: TextStyle(color: Color(0xFF9E9E9E)),
                    ),
                  )
                : ListView.builder(
                    itemExtent: 72,
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final isChecked = _selectedPaths.contains(item.path);
                      final isImported = importedSet.contains(item.path);
                      final isLiked = liked.contains(item.path);

                      return RepaintBoundary(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                          children: [
                            Checkbox(
                              key: Key('detected_checkbox_$index'),
                              value: isChecked,
                              activeColor: const Color(0xFF1DB954),
                              checkColor: Colors.black,
                              onChanged: (val) {
                                setState(() {
                                  if (val == true) {
                                    _selectedPaths.add(item.path);
                                  } else {
                                    _selectedPaths.remove(item.path);
                                  }
                                });
                              },
                            ),
                            Expanded(
                              child: GestureDetector(
                                onDoubleTap: () => _handleDoubleTap(item),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.only(right: 8),
                                  leading: MediaArtwork(
                                    item: item,
                                    size: 46,
                                    borderRadius: 6,
                                  ),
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
                                    style: const TextStyle(
                                      color: Color(0xFF9E9E9E),
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (widget.onToggleLike != null)
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              widget.onToggleLike!(item),
                                          icon: Icon(
                                            isLiked
                                                ? Icons.favorite_rounded
                                                : Icons.favorite_border_rounded,
                                            color: isLiked
                                                ? const Color(0xFF1DB954)
                                                : const Color(0xFF7A7A7A),
                                            size: 20,
                                          ),
                                        ),
                                      isImported
                                          ? const Icon(
                                              Icons.check_circle_rounded,
                                              color: Color(0xFF1DB954),
                                              size: 20,
                                            )
                                          : const Icon(
                                              Icons.play_arrow_rounded,
                                              color: Color(0xFFBDBDBD),
                                            ),
                                    ],
                                  ),
                                  onTap: () => widget.onPlayItem(item, items),
                                ),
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
      bottomNavigationBar: _selectedPaths.isEmpty
          ? widget.miniPlayer
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ElevatedButton.icon(
                  onPressed: _importSelected,
                  icon: const Icon(Icons.download_done_rounded),
                  label: Text(
                    'Import ${_selectedPaths.length} Selected to Home',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1DB954),
                    foregroundColor: Colors.black,
                    minimumSize: const Size.fromHeight(50),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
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
}
