import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/media_item.dart';
import '../services/artwork_service.dart';
import '../services/local_account_storage.dart';
import '../services/theme_accent.dart';
import '../widgets/media_artwork.dart';
import '../widgets/playlist_collage.dart';

/// Dedicated Artist / Creator page inspired by a modern dark social-profile
/// aesthetic:
/// - Atmospheric blurred/tinted hero banner with floating Back & Menu controls
/// - Centered overlapping circular avatar flanked by Plays & Tracks stats
/// - Handle, bold artist name, centered bio, and pill Play All + Shuffle/Share
/// - 2-column visual highlight cards for top/featured tracks
/// - Mostly Listened, Songs & Videos (with See more), Featured in Playlists,
///   and Other Creators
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
  static const Color _bgColor = Color(0xFF09090B);
  static const Color _surfaceColor = Color(0xFF18181C);
  static const Color _mutedText = Color(0xFF8E8E95);

  late String _artistName;
  String? _imagePath;
  String? _fallbackBannerArt;
  bool _showAllSongs = false;
  double _dx = 0;

  @override
  void initState() {
    super.initState();
    _artistName = widget.artistName;
    _imagePath = widget.initialImagePath;
    _resolveFallbackBanner();
  }

  Future<void> _resolveFallbackBanner() async {
    if (_imagePath != null &&
        _imagePath!.isNotEmpty &&
        File(_imagePath!).existsSync()) {
      return;
    }
    for (final item in widget.items.take(6)) {
      final cached = ArtworkService.instance.getCachedSync(item.path);
      if (cached != null && cached.isNotEmpty) {
        if (mounted) setState(() => _fallbackBannerArt = cached);
        return;
      }
      final loaded = await ArtworkService.instance.getArtworkPath(item);
      if (loaded != null && loaded.isNotEmpty && mounted) {
        setState(() => _fallbackBannerArt = loaded);
        return;
      }
    }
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
      backgroundColor: const Color(0xFF18181C),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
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
                labelStyle: const TextStyle(color: _mutedText),
                filled: true,
                fillColor: const Color(0xFF24242A),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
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
                      side: const BorderSide(color: Color(0xFF3E3E46)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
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
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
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

  void _shufflePlay() {
    if (widget.items.isEmpty) return;
    final shuffled = List<MediaItem>.from(widget.items)..shuffle();
    widget.onPlayItem(shuffled.first, shuffled);
  }

  String _formatCount(int value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}k';
    }
    return '$value';
  }

  String _buildHandle() {
    final slug = _artistName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return '@${slug.isEmpty ? 'creator' : slug}';
  }

  String _buildBio(int songCount, int videoCount) {
    final parts = <String>[];
    if (songCount > 0) parts.add('$songCount song${songCount == 1 ? '' : 's'}');
    if (videoCount > 0) {
      parts.add('$videoCount video${videoCount == 1 ? '' : 's'}');
    }
    final mediaSummary = parts.isEmpty ? 'local tracks' : parts.join(' & ');
    return '$mediaSummary in your library • Tap Play All or pick a highlight below';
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
      backgroundColor: const Color(0xFF222228),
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

  Widget _buildHeroBanner(BuildContext context, Color accent) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bannerHeight = 195.0 + topInset;
    const avatarRadius = 46.0;

    final hasCustomImg = _imagePath != null &&
        _imagePath!.isNotEmpty &&
        File(_imagePath!).existsSync();
    final bannerImagePath = hasCustomImg ? _imagePath : _fallbackBannerArt;
    final isAssetBanner =
        bannerImagePath != null && bannerImagePath.startsWith('assets/');
    final hasBannerImg = bannerImagePath != null &&
        (isAssetBanner || File(bannerImagePath).existsSync());

    return SizedBox(
      height: bannerHeight + avatarRadius,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Atmospheric banner background
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: bannerHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasBannerImg)
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: isAssetBanner
                        ? Image.asset(
                            bannerImagePath,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                _fallbackBannerGradient(accent),
                          )
                        : Image.file(
                            File(bannerImagePath),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                _fallbackBannerGradient(accent),
                          ),
                  )
                else
                  _fallbackBannerGradient(accent),
                // Warm/moody tint + smooth bottom fade into background
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.25),
                        accent.withValues(alpha: hasBannerImg ? 0.22 : 0.10),
                        _bgColor.withValues(alpha: 0.85),
                        _bgColor,
                      ],
                      stops: const [0.0, 0.45, 0.85, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Floating Back & More buttons
          Positioned(
            top: topInset + 8,
            left: 14,
            right: 14,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _CircleNavButton(
                  icon: Icons.chevron_left_rounded,
                  iconSize: 26,
                  onTap: () => Navigator.of(context).pop(),
                ),
                PopupMenuButton<String>(
                  color: const Color(0xFF1F1F25),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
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
                  child: const _CircleNavButton(
                    icon: Icons.more_vert_rounded,
                    iconSize: 20,
                  ),
                ),
              ],
            ),
          ),

          // Centered overlapping avatar with flanking stats
          Positioned(
            left: 20,
            right: 20,
            bottom: 0,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _StatColumn(
                      value: _formatCount(_totalPlays),
                      label: 'total plays',
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _pickArtistPicture,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: _bgColor,
                      shape: BoxShape.circle,
                    ),
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        _buildAvatar(radius: avatarRadius),
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: _bgColor, width: 2),
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 12,
                            color: Colors.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _StatColumn(
                      value: _formatCount(widget.items.length),
                      label: widget.items.length == 1 ? 'track' : 'tracks',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallbackBannerGradient(Color accent) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.3),
          radius: 1.1,
          colors: [
            accent.withValues(alpha: 0.65),
            const Color(0xFF3A1218),
            _bgColor,
          ],
        ),
      ),
    );
  }

  int get _totalPlays {
    var total = 0;
    for (final item in widget.items) {
      total += widget.playCounts[item.path] ?? 0;
    }
    return total;
  }

  Widget _buildHighlightCards(List<MediaItem> highlights, Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: highlights.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.78,
        ),
        itemBuilder: (context, index) {
          final item = highlights[index];
          final plays = widget.playCounts[item.path] ?? 0;
          return GestureDetector(
            onTap: () => widget.onPlayItem(item, widget.items),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: _surfaceColor,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) => MediaArtwork(
                      item: item,
                      size: constraints.maxWidth,
                      borderRadius: 0,
                    ),
                  ),
                  // Bottom dark gradient for readable caption
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.30),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.88),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                  // Top pill badges inspired by reference
                  Positioned(
                    top: 10,
                    left: 10,
                    right: 10,
                    child: Row(
                      children: [
                        _OverlayPill(
                          icon: Icons.play_arrow_rounded,
                          label: _formatCount(plays),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => widget.onAddToPlaylist(item),
                          child: _OverlayPill(
                            icon: item.isVideo
                                ? Icons.videocam_rounded
                                : Icons.playlist_add_rounded,
                            label: item.isVideo ? 'Video' : 'Add',
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Bottom track title & album
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.album,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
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

  @override
  Widget build(BuildContext context) {
    final songs = widget.items.where((e) => e.isAudio).length;
    final videos = widget.items.where((e) => e.isVideo).length;

    // Sort by play counts for highlights & Mostly Listened
    final sortedByPlays = List<MediaItem>.from(widget.items)
      ..sort(
        (a, b) => (widget.playCounts[b.path] ?? 0)
            .compareTo(widget.playCounts[a.path] ?? 0),
      );
    final popularTop = sortedByPlays
        .where((e) => (widget.playCounts[e.path] ?? 0) > 0)
        .take(5)
        .toList();
    final highlightCards = sortedByPlays.take(4).toList();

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
            backgroundColor: _bgColor,
            bottomNavigationBar: widget.miniPlayer,
            body: CustomScrollView(
              slivers: [
                // 0. Hero Banner + Avatar + Flanking Stats + Identity + Actions
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      _buildHeroBanner(context, accent),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          children: [
                            Text(
                              _buildHandle(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _mutedText,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _artistName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 25,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _buildBio(songs, videos),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFB3B3BC),
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 18),
                            // Signature white pill + 2 circular action buttons
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 48,
                                    child: ElevatedButton.icon(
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
                                        backgroundColor: Colors.white,
                                        disabledBackgroundColor:
                                            Colors.white24,
                                        foregroundColor: Colors.black,
                                        elevation: 0,
                                        textStyle: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                _ActionCircleButton(
                                  icon: Icons.shuffle_rounded,
                                  tooltip: 'Shuffle',
                                  onTap: widget.items.isEmpty
                                      ? null
                                      : _shufflePlay,
                                ),
                                const SizedBox(width: 10),
                                _ActionCircleButton(
                                  icon: Icons.ios_share_rounded,
                                  tooltip: 'Share',
                                  onTap: _shareArtist,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 1. 2-Column Highlight Cards (inspired by Pinterest reference)
                if (highlightCards.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _buildHighlightCards(highlightCards, accent),
                  ),

                // 2. Mostly Listened (Popular)
                if (popularTop.isNotEmpty) ...[
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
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
                                  color: _mutedText,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            MediaArtwork(item: item, size: 44, borderRadius: 8),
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
                          style: const TextStyle(color: _mutedText),
                        ),
                        onTap: () => widget.onPlayItem(item, popularTop),
                      );
                    },
                  ),
                ],

                // 3. All Songs & Videos + See More
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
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
                          MediaArtwork(item: item, size: 48, borderRadius: 8),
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
                        style: const TextStyle(color: _mutedText),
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

                // 4. Featured In Playlists
                if (featuredPlaylists.isNotEmpty) ...[
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 22, 20, 10),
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
                                    borderRadius: 12,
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

                // 5. Other Creators / Artists
                if (otherArtists.isNotEmpty) ...[
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 22, 20, 10),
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
                                          backgroundColor: _surfaceColor,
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

class _CircleNavButton extends StatelessWidget {
  const _CircleNavButton({
    required this.icon,
    this.iconSize = 22,
    this.onTap,
  });

  final IconData icon;
  final double iconSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Icon(icon, color: Colors.white, size: iconSize),
    );
    if (onTap == null) return child;
    return GestureDetector(onTap: onTap, child: child);
  }
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF8E8E95),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _ActionCircleButton extends StatelessWidget {
  const _ActionCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1F),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: Icon(
            icon,
            color: onTap == null ? Colors.white38 : Colors.white,
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _OverlayPill extends StatelessWidget {
  const _OverlayPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 12),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
