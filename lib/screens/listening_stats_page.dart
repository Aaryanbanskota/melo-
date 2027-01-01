import 'dart:io';
import 'package:flutter/material.dart';
import '../models/media_item.dart';
import '../services/local_account_storage.dart';
import '../widgets/media_artwork.dart';
import '../widgets/playlist_collage.dart';
import '../widgets/premium_animations.dart';

/// Lightweight Spotify-style Listening Stats & Analytics page.
class ListeningStatsPage extends StatefulWidget {
  const ListeningStatsPage({
    super.key,
    required this.storage,
    required this.allMedia,
    required this.artistImages,
    required this.onPlayItem,
    required this.onOpenArtistGroup,
    required this.onOpenAlbumGroup,
    this.miniPlayer,
  });

  final LocalAccountStorage storage;
  final List<MediaItem> allMedia;
  final Map<String, String> artistImages;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final void Function(String title, List<MediaItem> items) onOpenArtistGroup;
  final void Function(String title, List<MediaItem> items) onOpenAlbumGroup;
  final Widget? miniPlayer;

  @override
  State<ListeningStatsPage> createState() => _ListeningStatsPageState();
}

class _ListeningStatsPageState extends State<ListeningStatsPage> {
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  bool _loading = true;
  Map<String, dynamic> _analytics = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await widget.storage.loadListeningAnalytics();
    if (mounted) {
      setState(() {
        _analytics = data;
        _loading = false;
      });
    }
  }

  String _formatWeekRange(DateTime monday, {bool includeYear = true}) {
    final sunday = monday.add(const Duration(days: 6));
    final m1 = _months[monday.month - 1];
    final m2 = _months[sunday.month - 1];
    if (includeYear) {
      return '${monday.day} $m1 ${monday.year}–${sunday.day} $m2 ${sunday.year}';
    }
    if (monday.month == sunday.month) {
      return '${monday.day}–${sunday.day} $m2';
    }
    return '${monday.day} $m1–${sunday.day} $m2';
  }

  String _formatTimestamp(int tsMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(tsMs);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(date).inDays;

    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final timeStr = '$hour12:$min $amPm';

    if (diffDays == 0) return 'Today, $timeStr';
    if (diffDays == 1) return 'Yesterday, $timeStr';
    return '${dt.day} ${_months[dt.month - 1]}, $timeStr';
  }

  (String key, int count)? _topEntry(Map<String, dynamic>? map) {
    if (map == null || map.isEmpty) return null;
    String? bestKey;
    var bestCount = 0;
    for (final entry in map.entries) {
      final c = (entry.value as num?)?.toInt() ?? 0;
      if (c > bestCount) {
        bestCount = c;
        bestKey = entry.key;
      }
    }
    if (bestKey == null) return null;
    return (bestKey, bestCount);
  }

  String _topMediaLabel(MediaItem? item) {
    if (item == null) return 'Top song';
    if (item.extension.toLowerCase() == 'gif') return 'Top GIF';
    if (item.isVideo) return 'Top video';
    return 'Top song';
  }

  void _openArtist(String artistName) {
    final matches = widget.allMedia
        .where((m) => m.artist.toLowerCase() == artistName.toLowerCase())
        .toList();
    if (matches.isNotEmpty) {
      widget.onOpenArtistGroup(artistName, matches);
    } else if (widget.allMedia.isNotEmpty) {
      widget.onOpenArtistGroup(artistName, widget.allMedia);
    }
  }

  void _openAlbum(String albumName) {
    final matches = widget.allMedia
        .where((m) => m.album.toLowerCase() == albumName.toLowerCase())
        .toList();
    if (matches.isNotEmpty) {
      widget.onOpenAlbumGroup(albumName, matches);
    } else if (widget.allMedia.isNotEmpty) {
      widget.onOpenAlbumGroup(albumName, widget.allMedia);
    }
  }

  void _openMinutesBreakdown(
    int minutes,
    Map<String, dynamic>? tracksMap,
    Map<String, MediaItem> mediaByPath,
  ) {
    final entries = (tracksMap ?? const <String, dynamic>{}).entries.toList()
      ..sort(
        (a, b) => ((b.value as num?)?.toInt() ?? 0)
            .compareTo((a.value as num?)?.toInt() ?? 0),
      );
    final weekItems = entries
        .map((e) => (mediaByPath[e.key], (e.value as num?)?.toInt() ?? 0))
        .where((pair) => pair.$1 != null)
        .toList();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$minutes Minute${minutes == 1 ? '' : 's'} Listened',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Songs and artists played this week',
                style: TextStyle(color: Color(0xFF9E9E9E), fontSize: 13),
              ),
              const SizedBox(height: 12),
              if (weekItems.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'Play a song or video to see your listening breakdown.',
                    style: TextStyle(color: Color(0xFF9E9E9E)),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: weekItems.length,
                    itemBuilder: (_, i) {
                      final item = weekItems[i].$1!;
                      final plays = weekItems[i].$2;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: MediaArtwork(
                          item: item,
                          size: 44,
                          borderRadius: 6,
                        ),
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
                          '${item.artist} • $plays play${plays == 1 ? '' : 's'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFF9E9E9E)),
                        ),
                        trailing: const Icon(
                          Icons.play_arrow_rounded,
                          color: Color(0xFF1DB954),
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          widget.onPlayItem(item, [item]);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAllHistory(
    List<Map<String, dynamic>> history,
    Map<String, MediaItem> mediaByPath,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: const Color(0xFF121212),
          appBar: AppBar(
            backgroundColor: const Color(0xFF121212),
            foregroundColor: Colors.white,
            title: const Text(
              'When you listened',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: history.length,
            itemBuilder: (_, i) {
              final entry = history[i];
              final path = entry['path'] as String? ?? '';
              final item = mediaByPath[path];
              final title =
                  item?.title ?? (entry['title'] as String? ?? 'Unknown');
              final artist =
                  item?.artist ?? (entry['artist'] as String? ?? 'Local Media');
              final ts = (entry['ts'] as num?)?.toInt() ?? 0;

              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: item != null
                    ? MediaArtwork(item: item, size: 46, borderRadius: 6)
                    : const CircleAvatar(
                        backgroundColor: Color(0xFF282828),
                        child: Icon(Icons.history_rounded, color: Colors.white),
                      ),
                title: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '$artist • ${_formatTimestamp(ts)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF9E9E9E),
                    fontSize: 12.5,
                  ),
                ),
                onTap: item == null
                    ? null
                    : () => widget.onPlayItem(item, [item]),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final thisMonday = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    final thisWeekKey = LocalAccountStorage.weekKeyFor(now);

    final weeks =
        (_analytics['weeks'] as Map?)?.cast<String, dynamic>() ?? const {};
    final thisWeek =
        (weeks[thisWeekKey] as Map?)?.cast<String, dynamic>() ?? const {};
    final secondsThisWeek = (thisWeek['seconds'] as num?)?.toInt() ?? 0;
    final minutesThisWeek =
        secondsThisWeek > 0 ? (secondsThisWeek / 60).ceil() : 0;

    final mediaByPath = {for (final m in widget.allMedia) m.path: m};
    final tracksMap = (thisWeek['tracks'] as Map?)?.cast<String, dynamic>();
    final artistsMap = (thisWeek['artists'] as Map?)?.cast<String, dynamic>();
    final albumsMap = (thisWeek['albums'] as Map?)?.cast<String, dynamic>();
    final allAlbumsMap =
        (_analytics['albums'] as Map?)?.cast<String, dynamic>();

    final topSongEntry = _topEntry(tracksMap);
    final topArtistEntry = _topEntry(artistsMap);
    final topAlbumEntry = _topEntry(albumsMap) ?? _topEntry(allAlbumsMap);

    final topSongItem =
        topSongEntry != null ? mediaByPath[topSongEntry.$1] : null;

    final history = (_analytics['history'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    // Compute top album percentage share
    var totalAlbumPlays = 0;
    if (allAlbumsMap != null) {
      for (final v in allAlbumsMap.values) {
        totalAlbumPlays += (v as num?)?.toInt() ?? 0;
      }
    }
    final topAlbumShare = (topAlbumEntry != null && totalAlbumPlays > 0)
        ? ((topAlbumEntry.$2 / totalAlbumPlays) * 100).round()
        : 0;

    // Only show past weeks that actually have recorded listening data
    final pastWeekKeys = weeks.keys
        .where((k) => k != thisWeekKey)
        .toList()
      ..sort((a, b) => b.compareTo(a));

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF121212),
        foregroundColor: Colors.white,
        title: const Text(
          'Listening stats',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'About Listening Stats',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (ctx) => MeloSwipeDismissWrapper(
                    child: Scaffold(
                      backgroundColor: const Color(0xFF222222),
                    body: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextButton.icon(
                              onPressed: () => Navigator.of(ctx).pop(),
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.zero,
                              ),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'back',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const Spacer(),
                            Center(
                              child: Icon(
                                Icons.help_rounded,
                                color: Colors.white,
                                size: 120,
                              ),
                            ),
                            const SizedBox(height: 24),
                            const Center(
                              child: Text(
                                'Listening Stats',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'All listening minutes, top artists, top albums, and play timestamps are tracked 100% locally on your device.',
                              style: TextStyle(
                                color: Color(0xFFBDBDBD),
                                fontSize: 16,
                                height: 1.45,
                              ),
                            ),
                            const Spacer(),
                            Align(
                              alignment: Alignment.centerRight,
                              child: ElevatedButton(
                                onPressed: () => Navigator.of(ctx).pop(),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2CA64B),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: const Text(
                                  'Got it',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.info_outline_rounded, color: Colors.white),
          ),
        ],
      ),
      bottomNavigationBar: widget.miniPlayer,
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF1DB954)),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const Text(
                  'This week',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _formatWeekRange(thisMonday),
                  style: const TextStyle(
                    color: Color(0xFFBDBDBD),
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          _StatCard(
                            onTap: () => _openMinutesBreakdown(
                              minutesThisWeek,
                              tracksMap,
                              mediaByPath,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Text(
                                      'Minutes listened',
                                      style: TextStyle(
                                        color: Color(0xFFBDBDBD),
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    Spacer(),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: Color(0xFF9E9E9E),
                                      size: 18,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '$minutesThisWeek',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 34,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          _StatCard(
                            onTap: topSongItem == null
                                ? null
                                : () => widget.onPlayItem(
                                      topSongItem,
                                      [topSongItem],
                                    ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      _topMediaLabel(topSongItem),
                                      style: const TextStyle(
                                        color: Color(0xFFBDBDBD),
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    const Spacer(),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: Color(0xFF9E9E9E),
                                      size: 18,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  topSongItem?.title ?? 'No plays yet',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (topSongEntry != null) ...[
                                  const SizedBox(height: 4),
                                  _PlayDeltaBadge(count: topSongEntry.$2),
                                ],
                                const SizedBox(height: 10),
                                if (topSongItem != null)
                                  Center(
                                    child: MediaArtwork(
                                      item: topSongItem,
                                      size: 112,
                                      borderRadius: 8,
                                    ),
                                  )
                                else
                                  const SizedBox(
                                    height: 90,
                                    child: Center(
                                      child: Icon(
                                        Icons.music_note_rounded,
                                        color: Color(0xFF535353),
                                        size: 40,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        children: [
                          _StatCard(
                            onTap: topArtistEntry == null
                                ? null
                                : () => _openArtist(topArtistEntry.$1),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Text(
                                      'Top artist',
                                      style: TextStyle(
                                        color: Color(0xFFBDBDBD),
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    Spacer(),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: Color(0xFF9E9E9E),
                                      size: 18,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  topArtistEntry?.$1 ?? 'No plays yet',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (topArtistEntry != null) ...[
                                  const SizedBox(height: 4),
                                  _PlayDeltaBadge(count: topArtistEntry.$2),
                                ],
                                const SizedBox(height: 14),
                                Center(
                                  child: _ArtistCircleAvatar(
                                    artist: topArtistEntry?.$1 ?? '?',
                                    imagePath: topArtistEntry != null
                                        ? widget.artistImages[topArtistEntry.$1
                                            .trim()
                                            .toLowerCase()]
                                        : null,
                                    radius: 56,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          _StatCard(
                            onTap: topAlbumEntry == null
                                ? null
                                : () => _openAlbum(topAlbumEntry.$1),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Text(
                                      'Top album',
                                      style: TextStyle(
                                        color: Color(0xFFBDBDBD),
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    Spacer(),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: Color(0xFF9E9E9E),
                                      size: 18,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  topAlbumEntry?.$1 ?? 'No albums yet',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (topAlbumEntry != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '${topAlbumEntry.$2} plays',
                                      style: const TextStyle(
                                        color: Color(0xFF1DB954),
                                        fontSize: 12,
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
                  ],
                ),
                const SizedBox(height: 22),
                const Text(
                  'Your latest insights',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 170,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      Container(
                        width: 146,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF7B1FA2), Color(0xFF311B92)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            PlaylistCollage(
                              items: widget.allMedia.take(4).toList(),
                              size: 86,
                              borderRadius: 6,
                            ),
                            Text(
                              topAlbumShare > 0
                                  ? '$topAlbumShare% top album'
                                  : 'Keep listening',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        width: 210,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1E1E),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Most played album',
                              style: TextStyle(
                                color: Color(0xFFBDBDBD),
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              topAlbumEntry?.$1 ?? 'Play a few tracks first',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              topAlbumEntry != null
                                  ? '${topAlbumEntry.$2} total plays'
                                  : 'Stats update automatically',
                              style: const TextStyle(
                                color: Color(0xFF1DB954),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (pastWeekKeys.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  const Text(
                    'Past weeks',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...pastWeekKeys.map((key) {
                    final monday = DateTime.tryParse(key);
                    if (monday == null) return const SizedBox.shrink();
                    final wkMap =
                        (weeks[key] as Map?)?.cast<String, dynamic>();
                    final wkTopSong = _topEntry(
                      (wkMap?['tracks'] as Map?)?.cast<String, dynamic>(),
                    );
                    final wkTopArtist = _topEntry(
                      (wkMap?['artists'] as Map?)?.cast<String, dynamic>(),
                    );
                    final songItem =
                        wkTopSong != null ? mediaByPath[wkTopSong.$1] : null;
                    if (songItem == null && wkTopArtist == null) {
                      return const SizedBox.shrink();
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1A1A),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ListTile(
                        leading: songItem != null
                            ? MediaArtwork(
                                item: songItem,
                                size: 46,
                                borderRadius: 6,
                              )
                            : Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF282828),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Icon(
                                  Icons.music_note_rounded,
                                  color: Color(0xFF1DB954),
                                ),
                              ),
                        title: Text(
                          _formatWeekRange(monday, includeYear: false),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(
                          songItem != null
                              ? '${songItem.title} • ${wkTopSong!.$2} plays'
                              : '${wkTopArtist!.$1} • Top artist',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFBDBDBD),
                            fontSize: 13,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: Color(0xFF9E9E9E),
                        ),
                        onTap: songItem != null
                            ? () => widget.onPlayItem(songItem, [songItem])
                            : () => _openArtist(wkTopArtist!.$1),
                      ),
                    );
                  }),
                ],
                if (history.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Text(
                        'When you listened',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      if (history.length > 4)
                        TextButton(
                          onPressed: () =>
                              _openAllHistory(history, mediaByPath),
                          child: const Text(
                            'See All',
                            style: TextStyle(
                              color: Color(0xFF1DB954),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...history.take(4).map((entry) {
                    final path = entry['path'] as String? ?? '';
                    final item = mediaByPath[path];
                    final title =
                        item?.title ?? (entry['title'] as String? ?? 'Unknown');
                    final artist = item?.artist ??
                        (entry['artist'] as String? ?? 'Unknown');
                    final ts = (entry['ts'] as num?)?.toInt() ?? 0;

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: item != null
                          ? MediaArtwork(item: item, size: 44, borderRadius: 6)
                          : const CircleAvatar(
                              backgroundColor: Color(0xFF282828),
                              child: Icon(
                                Icons.history_rounded,
                                color: Colors.white,
                              ),
                            ),
                      title: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '$artist • ${_formatTimestamp(ts)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF9E9E9E),
                          fontSize: 12.5,
                        ),
                      ),
                      onTap: item == null
                          ? null
                          : () => widget.onPlayItem(item, [item]),
                    );
                  }),
                ],
              ],
            ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1A1A1A),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: child,
        ),
      ),
    );
  }
}

class _PlayDeltaBadge extends StatelessWidget {
  const _PlayDeltaBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF282828),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.arrow_drop_up_rounded,
            color: Color(0xFF1DB954),
            size: 16,
          ),
          Text(
            '$count',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ArtistCircleAvatar extends StatelessWidget {
  const _ArtistCircleAvatar({
    required this.artist,
    required this.imagePath,
    required this.radius,
  });

  final String artist;
  final String? imagePath;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (imagePath != null &&
        imagePath!.isNotEmpty &&
        File(imagePath!).existsSync()) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: FileImage(File(imagePath!)),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF2C2C2C),
      child: Text(
        artist.isNotEmpty ? artist[0].toUpperCase() : '?',
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.65,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
