import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/media_item.dart';
import '../services/local_account_storage.dart';
import '../services/theme_accent.dart';
import '../widgets/media_artwork.dart';
import '../widgets/playlist_collage.dart';

/// Dedicated Artist / Creator page with:
/// - Profile circle, artist name, bio, Play All & Share, and 3-dots menu (Edit/Share)
/// - Mostly Listened (Popular) songs
/// - All Songs with "See more" expansion
/// - Featured In Playlists
/// - Other Creators horizontal scroll
/// - Swipe-right to exit
class ArtistDetailPage extends StatefulWidget {
  const ArtistDetailPage({
    super.key,
    required this.artistName,
    required this.items,
    required this.storage,
    this.initialImagePath,
    this.playCounts = const {},
    this.playlists = const [],
    this.allMedia = const [],
    this.artistImages = const {},
    required this.onArtistImageUpdated,
    this.onRenameArtist,
    this.onOpenPlaylist,
    this.onOpenOtherArtist,
    required this.onPlayItem,
    required this.onAddToPlaylist,
    this.miniPlayer,
  });

  final String artistName;
  final List<MediaItem> items;
  final LocalAccountStorage storage;
  final String? initialImagePath;
  final Map<String, int> playCounts;
  final List<MediaPlaylist> playlists;
  final List<MediaItem> allMedia;
  final Map<String, String> artistImages;
  final ValueChanged<String?> onArtistImageUpdated;
  final Future<void> Function(String newName)? onRenameArtist;
  final void Function(MediaPlaylist playlist)? onOpenPlaylist;
  final void Function(String artistName, List<MediaItem> items)?
      onOpenOtherArtist;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final void Function(MediaItem item) onAddToPlaylist;
  final Widget? miniPlayer;

  @override
  State<ArtistDetailPage> createState() => _ArtistDetailPageState();
}

class _ArtistDetailPageState extends State<ArtistDetailPage> {
  late String _artistName;
  String? _imagePath;
  bool _showAllSongs = false;
  double _dx = 0;

  @override
  void initState() {
    super.initState();
    _artistName = widget.artistName;
    _imagePath = widget.initialImagePath;
  }

  Future<void> _pickArtistPicture() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 85,
      );
      if (picked == null || picked.path.isEmpty) return;

      var savedPath = picked.path;
      try {
        final appDir = await getApplicationSupportDirectory();
        final ext = picked.path.contains('.')
            ? picked.path.substring(picked.path.lastIndexOf('.'))
            : '.png';
        final safeKey = _artistName
            .trim()
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
        final target = File(
          '${appDir.path}/artist_${safeKey}_${DateTime.now().millisecondsSinceEpoch}$ext',
        );
        await File(picked.path).copy(target.path);
        savedPath = target.path;
      } catch (_) {}

      await widget.storage.saveArtistImage(_artistName, savedPath);
      if (!mounted) return;
      setState(() => _imagePath = savedPath);
      widget.onArtistImageUpdated(savedPath);
    } catch (_) {}
  }

  Future<void> _openEditCreatorSheet() async {
    final nameCtrl = TextEditingController(text: _artistName);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          MediaQuery.viewInsetsOf(ctx).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () async {
                await _pickArtistPicture();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: _buildAvatar(radius: 48),
            ),
            const SizedBox(height: 12),
            Text(
              _artistName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              maxLength: 50,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                counterText: '',
                labelText: 'Creator Name',
                labelStyle: const TextStyle(color: Color(0xFF9E9E9E)),
                filled: true,
                fillColor: const Color(0xFF2A2A2A),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await _pickArtistPicture();
                    },
                    icon: const Icon(Icons.photo_camera_rounded, size: 18),
                    label: const Text('Change Picture'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFF555555)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      final newName = nameCtrl.text.trim();
                      Navigator.of(ctx).pop();
                      if (newName.isNotEmpty &&
                          newName != _artistName &&
                          widget.onRenameArtist != null) {
                        await widget.onRenameArtist!(newName);
                        if (mounted) setState(() => _artistName = newName);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1DB954),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text(
                      'Save',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
  }

  Future<void> _shareArtist() async {
    final tracks = widget.items.take(5).map((e) => '• ${e.title}').join('\n');
    await Clipboard.setData(
      ClipboardData(
        text: '$_artistName on Melo (${widget.items.length} tracks)\n$tracks',
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Copied $_artistName details to clipboard')),
      );
    }
  }

  String _buildBio(int songCount, int videoCount) {
    final parts = <String>[];
    if (songCount > 0) parts.add('$songCount song${songCount == 1 ? '' : 's'}');
    if (videoCount > 0) {
      parts.add('$videoCount video${videoCount == 1 ? '' : 's'}');
    }
    final mediaSummary = parts.isEmpty ? 'local tracks' : parts.join(' and ');
    return "It's me $_artistName — hope you like my $mediaSummary.";
  }

  Widget _buildAvatar({required double radius}) {
    final hasImg = _imagePath != null &&
        _imagePath!.isNotEmpty &&
        File(_imagePath!).existsSync();
    if (hasImg) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: FileImage(File(_imagePath!)),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF282828),
      child: Text(
        _artistName.isNotEmpty ? _artistName[0].toUpperCase() : '?',
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.68,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final songs = widget.items.where((e) => e.isAudio).length;
    final videos = widget.items.where((e) => e.isVideo).length;

    // Mostly listened (popular) tracks by this artist
    final popular = List<MediaItem>.from(widget.items)
      ..sort(
        (a, b) => (widget.playCounts[b.path] ?? 0)
            .compareTo(widget.playCounts[a.path] ?? 0),
      );
    final popularTop = popular
        .where((e) => (widget.playCounts[e.path] ?? 0) > 0)
        .take(5)
        .toList();

    final visibleSongs =
        _showAllSongs ? widget.items : widget.items.take(5).toList();

    // Playlists featuring any track by this artist
    final artistPaths = widget.items.map((e) => e.path).toSet();
    final featuredPlaylists = widget.playlists
        .where((pl) => pl.itemPaths.any(artistPaths.contains))
        .toList();

    // Other creators/artists in the library
    final otherArtistsMap = <String, List<MediaItem>>{};
    for (final m in widget.allMedia) {
      if (m.artist.toLowerCase() != _artistName.toLowerCase()) {
        otherArtistsMap.putIfAbsent(m.artist, () => []).add(m);
      }
    }
    final otherArtists = otherArtistsMap.entries.toList();

    return ValueListenableBuilder<Color>(
      valueListenable: meloAccentNotifier,
      builder: (context, accent, _) => GestureDetector(
        onHorizontalDragUpdate: (d) {
          if (d.delta.dx > 0 || _dx > 0) {
            setState(() => _dx = (_dx + d.delta.dx).clamp(0.0, 380.0));
          }
        },
        onHorizontalDragEnd: (d) {
          if (_dx > 95 || (d.primaryVelocity ?? 0) > 450) {
            Navigator.of(context).pop();
          } else {
            setState(() => _dx = 0);
          }
        },
        child: AnimatedContainer(
          duration:
              _dx == 0 ? const Duration(milliseconds: 200) : Duration.zero,
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(_dx, 0, 0),
          child: Scaffold(
            backgroundColor: const Color(0xFF121212),
            bottomNavigationBar: widget.miniPlayer,
            body: CustomScrollView(
              slivers: [
                SliverAppBar(
                  backgroundColor: const Color(0xFF1E1E1E),
                  foregroundColor: Colors.white,
                  pinned: true,
                  title: Text(
                    _artistName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  actions: [
                    PopupMenuButton<String>(
                      color: const Color(0xFF282828),
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        color: Colors.white,
                      ),
                      onSelected: (val) {
                        if (val == 'edit') _openEditCreatorSheet();
                        if (val == 'share') _shareArtist();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(
                            'Edit creator profile',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'share',
                          child: Text(
                            'Share artist',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                SliverToBoxAdapter(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          accent.withValues(alpha: 0.32),
                          const Color(0xFF121212),
                        ],
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: _pickArtistPicture,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              _buildAvatar(radius: 52),
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF121212),
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 14,
                                  color: Colors.black,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _artistName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _buildBio(songs, videos),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFBDBDBD),
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ElevatedButton.icon(
                              onPressed: widget.items.isEmpty
                                  ? null
                                  : () => widget.onPlayItem(
                                        widget.items.first,
                                        widget.items,
                                      ),
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 22,
                              ),
                              label: const Text('Play All'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: Colors.black,
                                textStyle: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              onPressed: _shareArtist,
                              icon: const Icon(
                                Icons.ios_share_rounded,
                                size: 17,
                              ),
                              label: const Text('Share'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Color(0xFF4A4A4A)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // 1. Mostly Listened (Popular)
                if (popularTop.isNotEmpty) ...[
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 12, 20, 6),
                      child: Text(
                        'Mostly Listened',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  SliverList.builder(
                    itemCount: popularTop.length,
                    itemBuilder: (context, index) {
                      final item = popularTop[index];
                      final plays = widget.playCounts[item.path] ?? 0;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                        ),
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 20,
                              child: Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  color: Color(0xFFBDBDBD),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            MediaArtwork(item: item, size: 44, borderRadius: 6),
                          ],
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
                          '$plays play${plays == 1 ? '' : 's'} • ${item.album}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFF9E9E9E)),
                        ),
                        onTap: () => widget.onPlayItem(item, popularTop),
                      );
                    },
                  ),
                ],

                // 2. All Songs & Videos + See More
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                    child: Text(
                      'Songs & Videos (${widget.items.length})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: visibleSongs.length,
                  itemBuilder: (context, index) {
                    final item = visibleSongs[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 2,
                      ),
                      leading:
                          MediaArtwork(item: item, size: 48, borderRadius: 6),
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
                        '${item.isVideo ? "Video" : "Song"} • ${item.album}',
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
                      onTap: () => widget.onPlayItem(item, widget.items),
                    );
                  },
                ),
                if (widget.items.length > 5 && !_showAllSongs)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 6,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => setState(() => _showAllSongs = true),
                          child: Text(
                            'See more (${widget.items.length - 5} more)',
                            style: TextStyle(
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // 3. Featured In Playlists
                if (featuredPlaylists.isNotEmpty) ...[
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 20, 20, 10),
                      child: Text(
                        'Featured in Playlists',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 168,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: featuredPlaylists.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final pl = featuredPlaylists[index];
                          final plItems = widget.allMedia
                              .where((m) => pl.itemPaths.contains(m.path))
                              .toList();
                          return GestureDetector(
                            onTap: widget.onOpenPlaylist == null
                                ? null
                                : () => widget.onOpenPlaylist!(pl),
                            child: SizedBox(
                              width: 120,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  PlaylistCollage(
                                    items: plItems,
                                    customCoverPath: pl.customCoverPath,
                                    size: 120,
                                    borderRadius: 10,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    pl.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],

                // 4. Other Creators / Artists
                if (otherArtists.isNotEmpty) ...[
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 20, 20, 10),
                      child: Text(
                        'Other Creators',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 126,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: otherArtists.take(15).length,
                        separatorBuilder: (_, _) => const SizedBox(width: 14),
                        itemBuilder: (context, index) {
                          final entry = otherArtists[index];
                          final name = entry.key;
                          final img =
                              widget.artistImages[name.trim().toLowerCase()];
                          final hasImg = img != null &&
                              img.isNotEmpty &&
                              File(img).existsSync();
                          return GestureDetector(
                            onTap: widget.onOpenOtherArtist == null
                                ? null
                                : () =>
                                    widget.onOpenOtherArtist!(name, entry.value),
                            child: SizedBox(
                              width: 86,
                              child: Column(
                                children: [
                                  hasImg
                                      ? CircleAvatar(
                                          radius: 38,
                                          backgroundImage:
                                              FileImage(File(img)),
                                        )
                                      : CircleAvatar(
                                          radius: 38,
                                          backgroundColor:
                                              const Color(0xFF282828),
                                          child: Text(
                                            name.isNotEmpty
                                                ? name[0].toUpperCase()
                                                : '?',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 24,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                  const SizedBox(height: 6),
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 36)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
