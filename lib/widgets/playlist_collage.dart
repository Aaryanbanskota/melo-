import 'package:flutter/material.dart';
import '../models/media_item.dart';
import 'media_artwork.dart';

/// Spotify-style 2x2 artwork collage for playlists with up to 4 tracks.
class PlaylistCollage extends StatelessWidget {
  const PlaylistCollage({
    super.key,
    required this.items,
    this.size = 54,
    this.borderRadius = 6,
  });

  final List<MediaItem> items;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF2E2E2E),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: const Icon(Icons.queue_music_rounded, color: Colors.white),
      );
    }

    if (items.length < 4) {
      return MediaArtwork(
        item: items.first,
        size: size,
        borderRadius: borderRadius,
      );
    }

    final half = size / 2;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: Column(
          children: [
            Row(
              children: [
                MediaArtwork(item: items[0], size: half, borderRadius: 0),
                MediaArtwork(item: items[1], size: half, borderRadius: 0),
              ],
            ),
            Row(
              children: [
                MediaArtwork(item: items[2], size: half, borderRadius: 0),
                MediaArtwork(item: items[3], size: half, borderRadius: 0),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
