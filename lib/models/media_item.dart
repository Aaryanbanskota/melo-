import 'dart:convert';

enum MediaType { audio, video }

/// Represents a locally detected audio or video file with metadata & folder info.
class MediaItem {
  const MediaItem({
    required this.path,
    required this.title,
    required this.artist,
    this.album = 'Unknown Album',
    this.folder = 'Local',
    required this.type,
    required this.extension,
    required this.modifiedMs,
    required this.sizeBytes,
  });

  final String path;
  final String title;
  final String artist;
  final String album;
  final String folder;
  final MediaType type;
  final String extension;
  final int modifiedMs;
  final int sizeBytes;

  bool get isVideo => type == MediaType.video;
  bool get isAudio => type == MediaType.audio;

  MediaItem copyWith({
    String? title,
    String? artist,
    String? album,
    String? folder,
  }) {
    return MediaItem(
      path: path,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      folder: folder ?? this.folder,
      type: type,
      extension: extension,
      modifiedMs: modifiedMs,
      sizeBytes: sizeBytes,
    );
  }

  Map<String, dynamic> toJson() => {
        'path': path,
        'title': title,
        'artist': artist,
        'album': album,
        'folder': folder,
        'type': type.name,
        'extension': extension,
        'modifiedMs': modifiedMs,
        'sizeBytes': sizeBytes,
      };

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    return MediaItem(
      path: json['path'] as String,
      title: json['title'] as String,
      artist: json['artist'] as String? ?? 'Unknown Artist',
      album: json['album'] as String? ?? 'Unknown Album',
      folder: json['folder'] as String? ?? 'Local',
      type: (json['type'] as String) == 'video'
          ? MediaType.video
          : MediaType.audio,
      extension: json['extension'] as String? ?? '',
      modifiedMs: (json['modifiedMs'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }

  static String encodeList(List<MediaItem> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList());

  static List<MediaItem> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => MediaItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

/// Represents a user-created playlist of local media paths.
class MediaPlaylist {
  const MediaPlaylist({
    required this.id,
    required this.name,
    required this.itemPaths,
    this.isPinned = false,
    this.customCoverPath,
  });

  final String id;
  final String name;
  final List<String> itemPaths;
  final bool isPinned;
  final String? customCoverPath;

  MediaPlaylist copyWith({
    String? name,
    List<String>? itemPaths,
    bool? isPinned,
    String? customCoverPath,
    bool clearCustomCover = false,
  }) {
    return MediaPlaylist(
      id: id,
      name: name ?? this.name,
      itemPaths: itemPaths ?? this.itemPaths,
      isPinned: isPinned ?? this.isPinned,
      customCoverPath:
          clearCustomCover ? null : (customCoverPath ?? this.customCoverPath),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'itemPaths': itemPaths,
        'isPinned': isPinned,
        if (customCoverPath != null) 'customCoverPath': customCoverPath,
      };

  factory MediaPlaylist.fromJson(Map<String, dynamic> json) {
    return MediaPlaylist(
      id: json['id'] as String,
      name: json['name'] as String,
      itemPaths: (json['itemPaths'] as List<dynamic>).cast<String>(),
      isPinned: json['isPinned'] as bool? ?? false,
      customCoverPath: json['customCoverPath'] as String?,
    );
  }
}
