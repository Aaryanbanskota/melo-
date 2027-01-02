import 'dart:io';
import 'package:flutter/material.dart';
import '../models/media_item.dart';
import '../services/artwork_service.dart';

/// Displays embedded album cover art for music, frame previews for videos,
/// or a clean gradient + icon fallback. Uses synchronous memory cache to stay 60/120fps.
class MediaArtwork extends StatelessWidget {
  const MediaArtwork({
    super.key,
    required this.item,
    this.size = 56,
    this.borderRadius = 8,
  });

  final MediaItem item;
  final double size;
  final double borderRadius;

  static const _gradients = <List<Color>>[
    [Color(0xFF1DB954), Color(0xFF0F3D22)],
    [Color(0xFFE91E63), Color(0xFF4A148C)],
    [Color(0xFF2196F3), Color(0xFF0D47A1)],
    [Color(0xFFFF7043), Color(0xFFBF360C)],
    [Color(0xFF9C27B0), Color(0xFF311B92)],
    [Color(0xFF00ACC1), Color(0xFF004D40)],
  ];

  @override
  Widget build(BuildContext context) {
    final service = ArtworkService.instance;
    if (service.isCached(item.path)) {
      return _buildTile(service.getCachedSync(item.path));
    }

    return FutureBuilder<String?>(
      future: service.getArtworkPath(item),
      builder: (context, snapshot) => _buildTile(snapshot.data),
    );
  }

  Widget _buildTile(String? artPath) {
    final palette = _gradients[item.path.hashCode.abs() % _gradients.length];
    final hasArt = artPath != null && artPath.isNotEmpty;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: hasArt
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: palette,
              ),
        color: hasArt ? const Color(0xFF1E1E1E) : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: hasArt
          ? Stack(
              fit: StackFit.expand,
              children: [
                if (artPath.startsWith('assets/'))
                  Image.asset(
                    artPath,
                    fit: BoxFit.cover,
                    cacheWidth: (size * 2).round(),
                    errorBuilder: (_, _, _) => _fallbackIcon(),
                  )
                else
                  Image.file(
                    File(artPath),
                    fit: BoxFit.cover,
                    cacheWidth: (size * 2).round(),
                    errorBuilder: (_, _, _) => _fallbackIcon(),
                  ),
                if (item.isVideo)
                  Center(
                    child: Container(
                      padding: EdgeInsets.all(size * 0.08),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: size * 0.34,
                      ),
                    ),
                  ),
              ],
            )
          : _fallbackIcon(),
    );
  }

  Widget _fallbackIcon() {
    return Center(
      child: Icon(
        item.isVideo
            ? Icons.play_circle_fill_rounded
            : Icons.music_note_rounded,
        color: Colors.white.withValues(alpha: 0.92),
        size: size * 0.48,
      ),
    );
  }
}
