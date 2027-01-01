import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melo/main.dart';
import 'package:melo/models/media_item.dart';
import 'package:melo/services/local_account_storage.dart';
import 'package:melo/services/media_scanner_service.dart';
import 'package:melo/services/playback_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePlaybackController extends PlaybackController {
  _FakePlaybackController() : super(enablePlatformAudio: false);

  @override
  Future<void> playItem(
    MediaItem item, {
    List<MediaItem>? queue,
    bool previewOnly = false,
    bool audioOnly = false,
  }) async {}

  @override
  Future<void> togglePlayPause() async {}

  @override
  Future<void> seek(Duration target) async {}
}

class _FakeMediaScanner extends MediaScannerService {
  _FakeMediaScanner(this.items);
  final List<MediaItem> items;

  @override
  Future<MediaScanResult> scanDevice({
    Set<String> knownPaths = const {},
    bool detectNewFiles = true,
    List<String>? customRoots,
  }) async {
    final newlyAdded = detectNewFiles
        ? items.where((item) => !knownPaths.contains(item.path)).toList()
        : const <MediaItem>[];
    return MediaScanResult(allItems: items, newlyAddedItems: newlyAdded);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Onboarding -> first-time import box -> bulk import -> Home, Search & Library',
    (WidgetTester tester) async {
      final storage = LocalAccountStorage();
      final scanner = _FakeMediaScanner(const [
        MediaItem(
          path: '/tmp/Sajjan Raj Vaidya - Sasto Mutu.mp3',
          title: 'Sasto Mutu',
          artist: 'Sajjan Raj Vaidya',
          type: MediaType.audio,
          extension: 'mp3',
          modifiedMs: 2000,
          sizeBytes: 1024,
        ),
        MediaItem(
          path: '/tmp/Live_Concert.mp4',
          title: 'Live Concert',
          artist: 'Local Media',
          type: MediaType.video,
          extension: 'mp4',
          modifiedMs: 1000,
          sizeBytes: 2048,
        ),
      ]);

      await tester.pumpWidget(
        MeloApp(
          storage: storage,
          scanner: scanner,
          playbackController: _FakePlaybackController(),
          loadingDuration: const Duration(milliseconds: 50),
        ),
      );

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Aaryan');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('birthday_age_picker')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('terms_todo_box')));
      await tester.tap(find.byKey(const Key('terms_todo_box')));
      await tester.pump();

      final createBtnFinder = find.byKey(const Key('create_account_button'));
      await tester.ensureVisible(createBtnFinder);
      await tester.tap(createBtnFinder);
      await tester.pumpAndSettle();

      // First-time import prompt appears
      expect(find.byKey(const Key('first_import_dialog')), findsOneWidget);
      expect(
        find.text("Let's start with selecting the song you want to import."),
        findsOneWidget,
      );
      await tester.tap(find.text('Select Songs'));
      await tester.pumpAndSettle();

      // All Detected Media page opens; tick first song and import
      expect(find.text('All Detected Media'), findsOneWidget);
      await tester.tap(find.byKey(const Key('detected_checkbox_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import (1)'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Home screen now shows the 1 imported song
      expect(find.text('1 Songs'), findsOneWidget);
      expect(find.text('Sasto Mutu'), findsWidgets);

      // Search tab -> Browse Music category
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Music'));
      await tester.pumpAndSettle();
      expect(find.text('Music (1)'), findsOneWidget);

      // Your Library tab -> clean by default (Liked Songs only, no song dump)
      await tester.tap(find.text('Your Library'));
      await tester.pumpAndSettle();
      expect(find.text('Liked Songs'), findsOneWidget);
      expect(find.text('All Imported Songs & Videos'), findsNothing);

      // Tapping Liked Songs opens PlaylistDetailPage with Add, Sort, Select
      await tester.tap(find.text('Liked Songs'));
      await tester.pumpAndSettle();
      expect(find.text('Add'), findsOneWidget);
      expect(find.text('Select'), findsOneWidget);
    },
  );

  testWidgets('Prompts user when a new video is added after baseline scan', (
    WidgetTester tester,
  ) async {
    final storage = LocalAccountStorage();
    await storage.saveAccount(name: 'Maya', age: 24, acceptedTerms: true);
    await storage.saveFirstImportPromptShown(true);

    const existing = MediaItem(
      path: '/tmp/Existing - Track.mp3',
      title: 'Track',
      artist: 'Existing',
      type: MediaType.audio,
      extension: 'mp3',
      modifiedMs: 1000,
      sizeBytes: 512,
    );
    const addedVideo = MediaItem(
      path: '/tmp/New_Music_Video.mp4',
      title: 'New Music Video',
      artist: 'Local Media',
      type: MediaType.video,
      extension: 'mp4',
      modifiedMs: 2000,
      sizeBytes: 4096,
    );

    await storage.saveCachedMedia(const [existing]);
    final scanner = _FakeMediaScanner(const [existing, addedVideo]);

    await tester.pumpWidget(
      MeloApp(
        storage: storage,
        scanner: scanner,
        playbackController: _FakePlaybackController(),
        loadingDuration: const Duration(milliseconds: 50),
      ),
    );

    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('new_media_prompt_dialog')), findsOneWidget);
    expect(find.text('We noticed you added a video'), findsOneWidget);
  });

  test('MediaScannerService scans real directory for audio and video', () async {
    final tempDir = await Directory.systemTemp.createTemp('melo_scan_unit_');
    addTearDown(() => tempDir.delete(recursive: true));

    await File('${tempDir.path}/Artist - My Song.mp3').writeAsBytes([1, 2, 3]);
    await File('${tempDir.path}/Clip.mp4').writeAsBytes([4, 5, 6]);

    final scanner = MediaScannerService();
    final res = await scanner.scanDevice(
      customRoots: [tempDir.path],
      detectNewFiles: false,
    );
    expect(res.allItems.length, 2);
    expect(res.allItems.any((e) => e.isAudio && e.title == 'My Song'), isTrue);
    expect(res.allItems.any((e) => e.isVideo && e.title == 'Clip'), isTrue);
  });

  testWidgets('Fuzzy search matches "LOL" when typing "lolok"', (
    WidgetTester tester,
  ) async {
    final storage = LocalAccountStorage();
    await storage.saveAccount(name: 'Maya', age: 24, acceptedTerms: true);
    await storage.saveFirstImportPromptShown(true);

    const lolTrack = MediaItem(
      path: '/tmp/LOL.mp3',
      title: 'LOL',
      artist: 'Artist',
      type: MediaType.audio,
      extension: 'mp3',
      modifiedMs: 1000,
      sizeBytes: 512,
    );
    await storage.saveCachedMedia(const [lolTrack]);
    await storage.saveImportedPaths({'/tmp/LOL.mp3'});
    final scanner = _FakeMediaScanner(const [lolTrack]);

    await tester.pumpWidget(
      MeloApp(
        storage: storage,
        scanner: scanner,
        playbackController: _FakePlaybackController(),
        loadingDuration: const Duration(milliseconds: 50),
      ),
    );
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'lolok');
    await tester.pumpAndSettle();

    expect(find.text('LOL'), findsOneWidget);
  });
}
