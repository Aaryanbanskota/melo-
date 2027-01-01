import 'package:flutter/material.dart';
import '../../models/media_item.dart';
import '../../widgets/media_artwork.dart';
import '../info_pages.dart';

/// Search tab with instant filtering and working Browse All category filters.
class SearchTab extends StatefulWidget {
  const SearchTab({
    super.key,
    required this.mediaItems,
    required this.likedPaths,
    required this.onPlayItem,
    required this.onAddToPlaylist,
  });

  final List<MediaItem> mediaItems;
  final Set<String> likedPaths;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final void Function(MediaItem item) onAddToPlaylist;

  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';
  String? _activeCategory;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<MediaItem> _filteredItems() {
    Iterable<MediaItem> items = widget.mediaItems;

    if (_activeCategory == 'Music') {
      items = items.where((e) => e.isAudio);
    } else if (_activeCategory == 'Videos') {
      items = items.where((e) => e.isVideo);
    } else if (_activeCategory == 'Liked Songs') {
      items = items.where((e) => widget.likedPaths.contains(e.path));
    } else if (_activeCategory == 'Recently Added') {
      final sorted = items.toList()
        ..sort((a, b) => b.modifiedMs.compareTo(a.modifiedMs));
      items = sorted;
    }

    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      final scored = <(MediaItem item, double score)>[];
      for (final item in items) {
        final s = _fuzzyScore(q, item);
        if (s >= 0.45) {
          scored.add((item, s));
        }
      }
      scored.sort((a, b) => b.$2.compareTo(a.$2));
      return scored.map((e) => e.$1).toList();
    }

    return items.toList();
  }

  /// Typo-tolerant fuzzy matcher so queries like "lolok" still match "LOL".
  double _fuzzyScore(String q, MediaItem item) {
    final title = item.title.toLowerCase();
    final artist = item.artist.toLowerCase();
    final album = item.album.toLowerCase();

    if (title.contains(q) || artist.contains(q) || album.contains(q)) {
      return 1.0;
    }
    if (q.contains(title) && title.length >= 2) {
      return 0.9;
    }

    // Check individual words in title/artist as well as full title
    var best = _similarity(q, title);
    best = best > _similarity(q, artist) ? best : _similarity(q, artist);
    for (final word in title.split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      if (q.contains(word) && word.length >= 2) {
        best = best > 0.85 ? best : 0.85;
      }
      final wSim = _similarity(q, word);
      if (wSim > best) best = wSim;
    }
    return best;
  }

  double _similarity(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    final maxLen = a.length > b.length ? a.length : b.length;
    final dist = _levenshtein(a, b);
    final levScore = 1.0 - (dist / maxLen);

    // Subsequence bonus (e.g. "lolok" contains all chars of "lol" in order)
    int bi = 0;
    for (int ai = 0; ai < a.length && bi < b.length; ai++) {
      if (a[ai] == b[bi]) bi++;
    }
    final subScore = bi / b.length;
    return levScore > subScore * 0.8 ? levScore : subScore * 0.8;
  }

  int _levenshtein(String s, String t) {
    final m = s.length;
    final n = t.length;
    var prev = List<int>.generate(n + 1, (j) => j);
    var curr = List<int>.filled(n + 1, 0);
    for (int i = 1; i <= m; i++) {
      curr[0] = i;
      for (int j = 1; j <= n; j++) {
        final cost = s[i - 1] == t[j - 1] ? 0 : 1;
        final del = prev[j] + 1;
        final ins = curr[j - 1] + 1;
        final sub = prev[j - 1] + cost;
        curr[j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[n];
  }

  @override
  Widget build(BuildContext context) {
    final showResults = _query.isNotEmpty || _activeCategory != null;
    final results = showResults ? _filteredItems() : const <MediaItem>[];

    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 18, 16, 12),
            child: Text(
              'Search',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _controller,
              onChanged: (v) => setState(() => _query = v.trim()),
              style: const TextStyle(
                color: Color(0xFF121212),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                hintText: 'What do you want to listen to?',
                hintStyle: const TextStyle(
                  color: Color(0xFF535353),
                  fontWeight: FontWeight.w500,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: Color(0xFF121212),
                ),
                suffixIcon: showResults
                    ? IconButton(
                        onPressed: () {
                          _controller.clear();
                          setState(() {
                            _query = '';
                            _activeCategory = null;
                          });
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Color(0xFF121212),
                        ),
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ),
        if (showResults) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  Text(
                    _activeCategory != null
                        ? '$_activeCategory (${results.length})'
                        : 'Results (${results.length})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  if (_activeCategory != null)
                    TextButton(
                      onPressed: () => setState(() => _activeCategory = null),
                      child: const Text(
                        'Clear Filter',
                        style: TextStyle(color: Color(0xFF1DB954)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (results.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'No matching songs or videos found.',
                  style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 14),
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: results.length,
              itemBuilder: (context, index) {
                final item = results[index];
                return ListTile(
                  leading: MediaArtwork(item: item, size: 48, borderRadius: 6),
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
                      Icons.playlist_add_rounded,
                      color: Color(0xFFBDBDBD),
                    ),
                    onPressed: () => widget.onAddToPlaylist(item),
                  ),
                  onTap: () => widget.onPlayItem(item, results),
                );
              },
            ),
        ] else ...[
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 22, 16, 12),
              child: Text(
                'Browse all',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.count(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.75,
              children: [
                _CategoryCard(
                  title: 'Music',
                  color: const Color(0xFFD81B60),
                  icon: Icons.music_note_rounded,
                  onTap: () => setState(() => _activeCategory = 'Music'),
                ),
                _CategoryCard(
                  title: 'Videos',
                  color: const Color(0xFF00695C),
                  icon: Icons.videocam_rounded,
                  onTap: () => setState(() => _activeCategory = 'Videos'),
                ),
                _CategoryCard(
                  title: 'Liked Songs',
                  color: const Color(0xFF283593),
                  icon: Icons.favorite_rounded,
                  onTap: () => setState(() => _activeCategory = 'Liked Songs'),
                ),
                _CategoryCard(
                  title: 'All Media',
                  color: const Color(0xFF6A1B9A),
                  icon: Icons.library_music_rounded,
                  onTap: () => setState(() => _activeCategory = 'All Media'),
                ),
                _CategoryCard(
                  title: 'Recently Added',
                  color: const Color(0xFFE65100),
                  icon: Icons.bolt_rounded,
                  onTap: () =>
                      setState(() => _activeCategory = 'Recently Added'),
                ),
                _CategoryCard(
                  title: 'Open Source',
                  color: const Color(0xFF37474F),
                  icon: Icons.code_rounded,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MeloInfoPage.openSource(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 140)),
      ],
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.title,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Stack(
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            Positioned(
              right: -4,
              bottom: -4,
              child: Transform.rotate(
                angle: 0.35,
                child: Icon(
                  icon,
                  size: 46,
                  color: Colors.white.withValues(alpha: 0.28),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
