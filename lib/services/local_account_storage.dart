import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/media_item.dart';

/// Represents a locally stored user account.
class LocalAccount {
  const LocalAccount({
    required this.name,
    required this.age,
    required this.acceptedTerms,
    required this.createdAtIso,
    this.profileImagePath,
  });

  final String name;
  final int age;
  final bool acceptedTerms;
  final String createdAtIso;
  final String? profileImagePath;

  LocalAccount copyWith({
    String? name,
    int? age,
    String? profileImagePath,
  }) {
    return LocalAccount(
      name: name ?? this.name,
      age: age ?? this.age,
      acceptedTerms: acceptedTerms,
      createdAtIso: createdAtIso,
      profileImagePath: profileImagePath ?? this.profileImagePath,
    );
  }
}

/// Persists account details, cached media index, liked tracks, and playlists locally.
class LocalAccountStorage {
  static const _keyName = 'melo_account_name';
  static const _keyAge = 'melo_account_age';
  static const _keyAcceptedTerms = 'melo_account_accepted_terms';
  static const _keyCreatedAt = 'melo_account_created_at';
  static const _keyProfileImage = 'melo_account_profile_image';
  static const _keyCachedMedia = 'melo_cached_media_v1';
  static const _keyKnownPaths = 'melo_known_media_paths_v1';
  static const _keyLikedPaths = 'melo_liked_paths_v1';
  static const _keyPlaylists = 'melo_playlists_v1';
  static const _keyImportedPaths = 'melo_imported_paths_v1';
  static const _keyShowAllInLibrary = 'melo_show_all_in_library_v1';
  static const _keyFirstImportShown = 'melo_first_import_shown_v1';
  static const _keyQueuePaths = 'melo_queue_paths_v1';
  static const _keyQueueCurrentPath = 'melo_queue_current_path_v1';
  static const _keyCustomTags = 'melo_custom_tags_v1';
  static const _keyRecentPlayed = 'melo_recent_played_v1';
  static const _keyPlayCounts = 'melo_play_counts_v1';
  static const _keyCustomLyrics = 'melo_custom_lyrics_v1';
  static const _keyAccentColor = 'melo_accent_color_v1';
  static const _keyArtistImages = 'melo_artist_images_v1';
  static const _keyListeningAnalytics = 'melo_listening_analytics_v1';
  static const _keyOledBlack = 'melo_oled_black_v1';
  static const _keyEqPreset = 'melo_eq_preset_v1';
  static const _keyEqBass = 'melo_eq_bass_v1';
  static const _keyResumePositions = 'melo_resume_positions_v1';

  /// Loads the saved local account, or `null` if no valid account exists.
  Future<LocalAccount?> loadAccount() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_keyName);
    final age = prefs.getInt(_keyAge);
    final accepted = prefs.getBool(_keyAcceptedTerms) ?? false;
    final createdAt = prefs.getString(_keyCreatedAt) ?? '';
    final profileImage = prefs.getString(_keyProfileImage);

    if (name == null || name.trim().isEmpty || age == null || !accepted) {
      return null;
    }

    return LocalAccount(
      name: name,
      age: age,
      acceptedTerms: accepted,
      createdAtIso: createdAt,
      profileImagePath:
          (profileImage != null && profileImage.isNotEmpty) ? profileImage : null,
    );
  }

  /// Saves the local account details to persistent storage.
  Future<LocalAccount> saveAccount({
    required String name,
    required int age,
    required bool acceptedTerms,
    String? profileImagePath,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmedName = name.trim();
    final createdAt = DateTime.now().toIso8601String();

    await prefs.setString(_keyName, trimmedName);
    await prefs.setInt(_keyAge, age);
    await prefs.setBool(_keyAcceptedTerms, acceptedTerms);
    await prefs.setString(_keyCreatedAt, createdAt);
    if (profileImagePath != null && profileImagePath.isNotEmpty) {
      await prefs.setString(_keyProfileImage, profileImagePath);
    } else {
      await prefs.remove(_keyProfileImage);
    }

    return LocalAccount(
      name: trimmedName,
      age: age,
      acceptedTerms: acceptedTerms,
      createdAtIso: createdAt,
      profileImagePath: profileImagePath,
    );
  }

  /// Clears the stored local account.
  Future<void> clearAccount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyName);
    await prefs.remove(_keyAge);
    await prefs.remove(_keyAcceptedTerms);
    await prefs.remove(_keyCreatedAt);
    await prefs.remove(_keyProfileImage);
  }

  /// Loads cached media items for instant startup before background rescan.
  Future<List<MediaItem>> loadCachedMedia() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyCachedMedia);
    if (raw == null || raw.isEmpty) return [];
    try {
      return MediaItem.decodeList(raw);
    } catch (_) {
      return [];
    }
  }

  /// Saves the scanned media index and known paths.
  Future<void> saveCachedMedia(List<MediaItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCachedMedia, MediaItem.encodeList(items));
    await prefs.setStringList(
      _keyKnownPaths,
      items.map((e) => e.path).toList(),
    );
  }

  /// Returns whether a baseline media scan has already been recorded.
  Future<bool> hasBaselineScan() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_keyKnownPaths);
  }

  /// Loads previously known media paths for new-file diffing.
  Future<Set<String>> loadKnownPaths() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_keyKnownPaths) ?? []).toSet();
  }

  /// Loads liked track/video paths.
  Future<Set<String>> loadLikedPaths() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_keyLikedPaths) ?? []).toSet();
  }

  /// Saves liked track/video paths.
  Future<void> saveLikedPaths(Set<String> paths) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyLikedPaths, paths.toList());
  }

  /// Loads user-created playlists.
  Future<List<MediaPlaylist>> loadPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyPlaylists);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => MediaPlaylist.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Saves user-created playlists.
  Future<void> savePlaylists(List<MediaPlaylist> playlists) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyPlaylists,
      jsonEncode(playlists.map((e) => e.toJson()).toList()),
    );
  }

  /// Loads paths of songs/videos imported into the Home screen.
  Future<Set<String>> loadImportedPaths() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_keyImportedPaths) ?? []).toSet();
  }

  /// Saves paths of imported songs/videos.
  Future<void> saveImportedPaths(Set<String> paths) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyImportedPaths, paths.toList());
  }

  /// Whether Library should also list all individual songs/videos.
  Future<bool> loadShowAllInLibrary() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyShowAllInLibrary) ?? false;
  }

  Future<void> saveShowAllInLibrary(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowAllInLibrary, value);
  }

  Future<bool> loadFirstImportPromptShown() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyFirstImportShown) ?? false;
  }

  Future<void> saveFirstImportPromptShown(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyFirstImportShown, value);
  }

  /// Saves the persistent "Up Next" play queue and active track path.
  Future<void> saveQueue(List<String> paths, String? currentPath) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyQueuePaths, paths);
    if (currentPath != null) {
      await prefs.setString(_keyQueueCurrentPath, currentPath);
    } else {
      await prefs.remove(_keyQueueCurrentPath);
    }
  }

  /// Loads the persisted "Up Next" play queue paths and last active path.
  Future<(List<String>, String?)> loadQueue() async {
    final prefs = await SharedPreferences.getInstance();
    final paths = prefs.getStringList(_keyQueuePaths) ?? const [];
    final current = prefs.getString(_keyQueueCurrentPath);
    return (paths, current);
  }

  /// Loads user-edited manual metadata tags keyed by file path.
  Future<Map<String, Map<String, String>>> loadCustomTags() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyCustomTags);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(k, Map<String, String>.from(v as Map)),
      );
    } catch (_) {
      return {};
    }
  }

  /// Saves user-edited manual metadata tags for a track.
  Future<void> saveCustomTag({
    required String path,
    required String title,
    required String artist,
    required String album,
  }) async {
    final tags = await loadCustomTags();
    tags[path] = {'title': title, 'artist': artist, 'album': album};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCustomTags, jsonEncode(tags));
  }

  /// Records a play event for Recently Played and On Repeat stats.
  Future<void> recordPlay(String path) async {
    final prefs = await SharedPreferences.getInstance();
    final recent = List<String>.from(prefs.getStringList(_keyRecentPlayed) ?? []);
    recent.remove(path);
    recent.insert(0, path);
    if (recent.length > 25) recent.removeRange(25, recent.length);
    await prefs.setStringList(_keyRecentPlayed, recent);

    final rawCounts = prefs.getString(_keyPlayCounts);
    final counts = rawCounts != null && rawCounts.isNotEmpty
        ? Map<String, int>.from(
            (jsonDecode(rawCounts) as Map).map(
              (k, v) => MapEntry(k as String, (v as num).toInt()),
            ),
          )
        : <String, int>{};
    counts[path] = (counts[path] ?? 0) + 1;
    await prefs.setString(_keyPlayCounts, jsonEncode(counts));
  }

  /// Loads Recently Played paths and play counts.
  Future<(List<String> recent, Map<String, int> counts)> loadPlayStats() async {
    final prefs = await SharedPreferences.getInstance();
    final recent = prefs.getStringList(_keyRecentPlayed) ?? const [];
    final rawCounts = prefs.getString(_keyPlayCounts);
    if (rawCounts == null || rawCounts.isEmpty) {
      return (recent, const <String, int>{});
    }
    try {
      final counts = Map<String, int>.from(
        (jsonDecode(rawCounts) as Map).map(
          (k, v) => MapEntry(k as String, (v as num).toInt()),
        ),
      );
      return (recent, counts);
    } catch (_) {
      return (recent, const <String, int>{});
    }
  }

  /// Loads user-saved lyrics for a track path.
  Future<String?> loadCustomLyrics(String path) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyCustomLyrics);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map[path] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Saves user-saved lyrics for a track path.
  Future<void> saveCustomLyrics(String path, String lyrics) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyCustomLyrics);
    final map = raw != null && raw.isNotEmpty
        ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
        : <String, dynamic>{};
    if (lyrics.trim().isEmpty) {
      map.remove(path);
    } else {
      map[path] = lyrics;
    }
    await prefs.setString(_keyCustomLyrics, jsonEncode(map));
  }

  /// Loads user-selected accent color ARGB value (defaults to Spotify Green).
  Future<int> loadAccentColor() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyAccentColor) ?? 0xFF1DB954;
  }

  /// Saves user-selected accent color ARGB value.
  Future<void> saveAccentColor(int argb) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyAccentColor, argb);
  }

  /// Removes a track path from Recently Played and play counts (e.g. on delete).
  Future<void> removeFromPlayStats(String path) async {
    final prefs = await SharedPreferences.getInstance();
    final recent = List<String>.from(prefs.getStringList(_keyRecentPlayed) ?? []);
    if (recent.remove(path)) {
      await prefs.setStringList(_keyRecentPlayed, recent);
    }

    final rawCounts = prefs.getString(_keyPlayCounts);
    if (rawCounts != null && rawCounts.isNotEmpty) {
      try {
        final counts = Map<String, dynamic>.from(jsonDecode(rawCounts) as Map);
        if (counts.remove(path) != null) {
          await prefs.setString(_keyPlayCounts, jsonEncode(counts));
        }
      } catch (_) {}
    }
  }

  /// Loads custom artist avatar paths keyed by lowercase artist name.
  Future<Map<String, String>> loadArtistImages() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyArtistImages);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v as String));
    } catch (_) {
      return {};
    }
  }

  /// Saves or clears a custom artist avatar image path.
  Future<void> saveArtistImage(String artist, String? imagePath) async {
    final map = await loadArtistImages();
    final key = artist.trim().toLowerCase();
    if (imagePath == null || imagePath.isEmpty) {
      map.remove(key);
    } else {
      map[key] = imagePath;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyArtistImages, jsonEncode(map));
  }

  /// Returns ISO Monday week key like `2026-12-28` for a given [DateTime].
  static String weekKeyFor(DateTime dt) {
    final local = DateTime(dt.year, dt.month, dt.day);
    final monday = local.subtract(Duration(days: local.weekday - 1));
    final m = monday.month.toString().padLeft(2, '0');
    final d = monday.day.toString().padLeft(2, '0');
    return '${monday.year}-$m-$d';
  }

  /// Records lightweight listening analytics (week totals, album counts, and timestamps).
  Future<void> recordListeningEvent({
    required MediaItem item,
    int secondsListened = 0,
    bool countPlay = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyListeningAnalytics);
    Map<String, dynamic> data;
    try {
      data = raw != null && raw.isNotEmpty
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};
    } catch (_) {
      data = <String, dynamic>{};
    }

    final now = DateTime.now();
    final wk = weekKeyFor(now);
    final weeks = Map<String, dynamic>.from(data['weeks'] as Map? ?? {});
    final weekMap = Map<String, dynamic>.from(weeks[wk] as Map? ?? {});

    if (secondsListened > 0) {
      weekMap['seconds'] =
          ((weekMap['seconds'] as num?)?.toInt() ?? 0) + secondsListened;
    }

    if (countPlay) {
      final tracks =
          Map<String, dynamic>.from(weekMap['tracks'] as Map? ?? {});
      tracks[item.path] = ((tracks[item.path] as num?)?.toInt() ?? 0) + 1;
      weekMap['tracks'] = tracks;

      final artists =
          Map<String, dynamic>.from(weekMap['artists'] as Map? ?? {});
      artists[item.artist] = ((artists[item.artist] as num?)?.toInt() ?? 0) + 1;
      weekMap['artists'] = artists;

      final albums =
          Map<String, dynamic>.from(weekMap['albums'] as Map? ?? {});
      albums[item.album] = ((albums[item.album] as num?)?.toInt() ?? 0) + 1;
      weekMap['albums'] = albums;

      // Also update global album counts
      final allAlbums =
          Map<String, dynamic>.from(data['albums'] as Map? ?? {});
      allAlbums[item.album] =
          ((allAlbums[item.album] as num?)?.toInt() ?? 0) + 1;
      data['albums'] = allAlbums;

      // Deduplicate by path so each song appears once with its latest timestamp (max 20, max 30 days)
      final cutoffMs =
          now.subtract(const Duration(days: 30)).millisecondsSinceEpoch;
      final history = List<Map<String, dynamic>>.from(
        (data['history'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((e) =>
                ((e['ts'] as num?)?.toInt() ?? 0) >= cutoffMs &&
                e['path'] != item.path),
      );
      history.insert(0, {
        'path': item.path,
        'title': item.title,
        'artist': item.artist,
        'album': item.album,
        'ts': now.millisecondsSinceEpoch,
      });
      if (history.length > 20) history.removeRange(20, history.length);
      data['history'] = history;
    }

    weeks[wk] = weekMap;
    // Auto-prune weeks older than 30 days so storage stays tiny and fast
    final weekCutoff = now.subtract(const Duration(days: 30));
    weeks.removeWhere((k, _) {
      final parsed = DateTime.tryParse(k);
      return parsed != null && parsed.isBefore(weekCutoff);
    });
    data['weeks'] = weeks;

    await prefs.setString(_keyListeningAnalytics, jsonEncode(data));
  }

  /// Loads compact listening analytics map, pruning entries older than 30 days.
  Future<Map<String, dynamic>> loadListeningAnalytics() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyListeningAnalytics);
    if (raw == null || raw.isEmpty) return {};
    try {
      final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final now = DateTime.now();
      final weekCutoff = now.subtract(const Duration(days: 30));
      final cutoffMs = weekCutoff.millisecondsSinceEpoch;

      final weeks = Map<String, dynamic>.from(data['weeks'] as Map? ?? {});
      weeks.removeWhere((k, _) {
        final parsed = DateTime.tryParse(k);
        return parsed != null && parsed.isBefore(weekCutoff);
      });
      data['weeks'] = weeks;

      final history = (data['history'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) => ((e['ts'] as num?)?.toInt() ?? 0) >= cutoffMs)
          .take(20)
          .toList();
      data['history'] = history;
      return data;
    } catch (_) {
      return {};
    }
  }

  /// Exports playlists, liked tracks, imported paths, custom tags, artist images,
  /// and listening analytics as a compact JSON backup string.
  Future<String> exportBackupJson() async {
    final prefs = await SharedPreferences.getInstance();
    final backup = <String, dynamic>{
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'playlists': prefs.getString(_keyPlaylists),
      'liked': prefs.getStringList(_keyLikedPaths) ?? const <String>[],
      'imported': prefs.getStringList(_keyImportedPaths) ?? const <String>[],
      'customTags': prefs.getString(_keyCustomTags),
      'artistImages': prefs.getString(_keyArtistImages),
      'analytics': prefs.getString(_keyListeningAnalytics),
    };
    return jsonEncode(backup);
  }

  /// Restores Melo playlists, likes, tags, and stats from a JSON backup string.
  Future<bool> importBackupJson(String raw) async {
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (!decoded.containsKey('version')) return false;
      final prefs = await SharedPreferences.getInstance();

      final pl = decoded['playlists'] as String?;
      if (pl != null) await prefs.setString(_keyPlaylists, pl);

      final liked = (decoded['liked'] as List?)?.cast<String>();
      if (liked != null) await prefs.setStringList(_keyLikedPaths, liked);

      final imported = (decoded['imported'] as List?)?.cast<String>();
      if (imported != null) {
        await prefs.setStringList(_keyImportedPaths, imported);
      }

      final tags = decoded['customTags'] as String?;
      if (tags != null) await prefs.setString(_keyCustomTags, tags);

      final artists = decoded['artistImages'] as String?;
      if (artists != null) await prefs.setString(_keyArtistImages, artists);

      final analytics = decoded['analytics'] as String?;
      if (analytics != null) {
        await prefs.setString(_keyListeningAnalytics, analytics);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> loadOledBlack() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyOledBlack) ?? false;
  }

  Future<void> saveOledBlack(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyOledBlack, enabled);
  }

  Future<(String preset, int bass)> loadEqualizer() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      prefs.getString(_keyEqPreset) ?? 'Flat',
      prefs.getInt(_keyEqBass) ?? 0,
    );
  }

  Future<void> saveEqualizer(String preset, int bass) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyEqPreset, preset);
    await prefs.setInt(_keyEqBass, bass);
  }

  Future<int> loadResumePositionMs(String path) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyResumePositions);
    if (raw == null || raw.isEmpty) return 0;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return (map[path] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> saveResumePositionMs(String path, int ms) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyResumePositions);
    Map<String, dynamic> map;
    try {
      map = raw != null && raw.isNotEmpty
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};
    } catch (_) {
      map = <String, dynamic>{};
    }
    if (ms <= 5000) {
      map.remove(path);
    } else {
      map[path] = ms;
      while (map.length > 50) {
        map.remove(map.keys.first);
      }
    }
    await prefs.setString(_keyResumePositions, jsonEncode(map));
  }
}
