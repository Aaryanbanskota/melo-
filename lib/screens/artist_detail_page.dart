import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/media_item.dart';
import '../services/local_account_storage.dart';
import '../services/theme_accent.dart';
import '../widgets/media_artwork.dart';

/// Dedicated Artist page showing circular artist avatar (editable),
/// dynamic bio, track/video count, and playable list of tracks.
class ArtistDetailPage extends StatefulWidget {
  const ArtistDetailPage({
    super.key,
    required this.artistName,
    required this.items,
    required this.storage,
    this.initialImagePath,
    required this.onArtistImageUpdated,
    required this.onPlayItem,
    required this.onAddToPlaylist,
    this.miniPlayer,
  });

  final String artistName;
  final List<MediaItem> items;
  final LocalAccountStorage storage;
  final String? initialImagePath;
  final ValueChanged<String?> onArtistImageUpdated;
  final void Function(MediaItem item, List<MediaItem> queue) onPlayItem;
  final void Function(MediaItem item) onAddToPlaylist;
  final Widget? miniPlayer;

  @override
  State<ArtistDetailPage> createState() => _ArtistDetailPageState();
}

class _ArtistDetailPageState extends State<ArtistDetailPage> {
  String? _imagePath;
  double _dx = 0;

  @override
  void initState() {
    super.initState();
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
        final safeKey = widget.artistName
            .trim()
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
        final target = File(
          '${appDir.path}/artist_${safeKey}_${DateTime.now().millisecondsSinceEpoch}$ext',
        );
        await File(picked.path).copy(target.path);
        savedPath = target.path;
      } catch (_) {}

      await widget.storage.saveArtistImage(widget.artistName, savedPath);
      if (!mounted) return;
      setState(() => _imagePath = savedPath);
      widget.onArtistImageUpdated(savedPath);
    } catch (_) {}
  }

  String _buildBio(int songCount, int videoCount) {
    final parts = <String>[];
    if (songCount > 0) parts.add('$songCount song${songCount == 1 ? '' : 's'}');
    if (videoCount > 0) {
      parts.add('$videoCount video${videoCount == 1 ? '' : 's'}');
    }
    final mediaSummary =
        parts.isEmpty ? 'local tracks' : parts.join(' and ');
    return "It's me ${widget.artistName} — hope you like my $mediaSummary.";
  }

  @override
  Widget build(BuildContext context) {
    final songs = widget.items.where((e) => e.isAudio).length;
    final videos = widget.items.where((e) => e.isVideo).length;
    final hasImg = _imagePath != null &&
        _imagePath!.isNotEmpty &&
        File(_imagePath!).existsSync();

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
                    widget.artistName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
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
                              hasImg
                                  ? CircleAvatar(
                                      radius: 52,
                                      backgroundImage:
                                          FileImage(File(_imagePath!)),
                                    )
                                  : CircleAvatar(
                                      radius: 52,
                                      backgroundColor:
                                          const Color(0xFF282828),
                                      child: Text(
                                        widget.artistName.isNotEmpty
                                            ? widget.artistName[0]
                                                .toUpperCase()
                                            : '?',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 36,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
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
                          widget.artistName,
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
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: Row(
                      children: [
                        Text(
                          '${widget.items.length} item${widget.items.length == 1 ? '' : 's'}',
                          style: const TextStyle(
                            color: Color(0xFF9E9E9E),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        ElevatedButton.icon(
                          onPressed: widget.items.isEmpty
                              ? null
                              : () => widget.onPlayItem(
                                    widget.items.first,
                                    widget.items,
                                  ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 22),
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
                      ],
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: widget.items.length,
                  itemBuilder: (context, index) {
                    final item = widget.items[index];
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
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
