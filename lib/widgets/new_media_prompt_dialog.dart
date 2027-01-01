import 'package:flutter/material.dart';
import '../models/media_item.dart';
import 'media_artwork.dart';

enum NewMediaAction { addToPlaylist, addToApp, dismiss }

/// Pop-up dialog shown whenever Melo auto-detects newly added songs or videos.
class NewMediaPromptDialog extends StatelessWidget {
  const NewMediaPromptDialog({
    super.key,
    required this.newItems,
  });

  final List<MediaItem> newItems;

  @override
  Widget build(BuildContext context) {
    final hasVideo = newItems.any((e) => e.isVideo);
    final hasAudio = newItems.any((e) => e.isAudio);

    final String title;
    final String subtitle;

    if (hasVideo && !hasAudio) {
      title = 'We noticed you added a video';
      subtitle =
          'Would you like to add it to your playlist or in this app?';
    } else if (hasAudio && !hasVideo) {
      title = 'We noticed you added a song';
      subtitle =
          'Would you like to add it to your playlist or keep it in this app?';
    } else {
      title = 'We noticed you added a video or a song';
      subtitle =
          'Would you like to add ${newItems.length} new items to your playlist or in this app?';
    }

    final preview = newItems.first;

    return AlertDialog(
      key: const Key('new_media_prompt_dialog'),
      backgroundColor: const Color(0xFF222222),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            subtitle,
            style: const TextStyle(
              color: Color(0xFFBDBDBD),
              fontSize: 14,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C2C),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                MediaArtwork(item: preview, size: 46, borderRadius: 8),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        preview.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        newItems.length > 1
                            ? '+ ${newItems.length - 1} more detected'
                            : (preview.isVideo ? 'Video' : 'Song'),
                        style: const TextStyle(
                          color: Color(0xFF9E9E9E),
                          fontSize: 12,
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
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(NewMediaAction.dismiss),
          child: const Text(
            'Dismiss',
            style: TextStyle(color: Color(0xFF9E9E9E)),
          ),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(NewMediaAction.addToApp),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFF4A4A4A)),
          ),
          child: const Text('Add to App'),
        ),
        ElevatedButton(
          onPressed: () =>
              Navigator.of(context).pop(NewMediaAction.addToPlaylist),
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
    );
  }
}
