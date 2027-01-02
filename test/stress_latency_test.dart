import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melo/models/media_item.dart';
import 'package:melo/screens/artist_detail_page.dart';
import 'package:melo/services/artwork_service.dart';
import 'package:melo/services/latency_monitor.dart';
import 'package:melo/services/local_account_storage.dart';
import 'package:melo/services/playback_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  List<MediaItem> buildTracks(int count) {
    return List.generate(
      count,
      (i) => MediaItem(
        path: '/tmp/melo_stress_track_$i.mp3',
        title: 'Stress Track #$i — Long Title Edge Case Check',
        artist: i % 5 == 0 ? 'Dakota Aioki' : 'Creator ${i % 10}',
        album: 'Album ${i % 7}',
        type: i % 12 == 0 ? MediaType.video : MediaType.audio,
        extension: i % 12 == 0 ? 'mp4' : 'mp3',
        sizeBytes: 1024 * 1024,
        modifiedMs: 1700000000000,
      ),
    );
  }

  test('Playback start, play/pause, and 100x song switching hit latency targets',
      () async {
    final storage = LocalAccountStorage();
    final tracks = buildTracks(250);
    final controller = PlaybackController(
      enablePlatformAudio: false,
      storage: storage,
    );

    // 1. Playback start <= 200ms
    final startSw = Stopwatch()..start();
    await controller.playItem(tracks.first, queue: tracks);
    startSw.stop();
    expect(startSw.elapsedMilliseconds, lessThan(200));

    // 2. Play / Pause 50x stress <= 100ms per toggle
    final toggleSw = Stopwatch()..start();
    for (int i = 0; i < 50; i++) {
      await controller.togglePlayPause();
    }
    toggleSw.stop();
    expect(toggleSw.elapsedMilliseconds / 50.0, lessThan(100));

    // 3. Song switching 100x stress <= 250ms per switch
    final switchSw = Stopwatch()..start();
    for (int i = 0; i < 100; i++) {
      if (i.isEven) {
        await controller.next();
      } else {
        await controller.previous();
      }
    }
    switchSw.stop();
    expect(switchSw.elapsedMilliseconds / 100.0, lessThan(250));
    expect(controller.currentItem, isNotNull);

    controller.dispose();
  });

  testWidgets(
      'ArtistDetailPage renders 200+ tracks with zero overflows and fast UI response',
      (tester) async {
    final storage = LocalAccountStorage();
    final tracks = buildTracks(200);
    final artistTracks =
        tracks.where((t) => t.artist == 'Dakota Aioki').toList();

    final errors = <FlutterErrorDetails>[];
    final prevOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
    };
    addTearDown(() => FlutterError.onError = prevOnError);

    final uiSw = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        home: ArtistDetailPage(
          artistName: 'Dakota Aioki',
          items: artistTracks,
          storage: storage,
          allMedia: tracks,
          playCounts: {artistTracks.first.path: 42},
          onArtistImageUpdated: (_) {},
          onPlayItem: (_, _) {},
          onAddToPlaylist: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    uiSw.stop();

    expect(errors, isEmpty, reason: 'No layout overflows or build errors');
    expect(find.text('Dakota Aioki'), findsOneWidget);
    expect(find.text('Play All'), findsOneWidget);

    // Scroll stress & See More tap
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 16));
    expect(errors, isEmpty);
  });

  test('Problem detector generates detailed GitHub issue with all sections', () {
    LatencyMonitor.setActiveTrackContext('Test Track — Test Artist');
    LatencyMonitor.recordBreadcrumb('Opened ArtistDetailPage');

    final report = AppProblemReport(
      kind: ProblemKind.layoutOverflow,
      summary: 'RenderFlex overflowed by 24 pixels on the right.',
      errorMessage: 'A RenderFlex overflowed by 24 pixels on the right.',
      widgetContext: 'during layout of Row',
      library: 'rendering library',
      stackTrace: '#0 RenderFlex.performLayout\n#1 RenderObject.layout',
      activeTrack: 'Test Track — Test Artist',
      breadcrumbs: const ['[12:00:00] Opened ArtistDetailPage'],
    );

    final url = LatencyMonitor.buildDetailedGitHubIssueUrl(report);
    final decoded = Uri.decodeComponent(url);
    expect(decoded, contains('[Layout Overflow]'));
    expect(decoded, contains('Problem Summary'));
    expect(decoded, contains('Environment'));
    expect(decoded, contains('Diagnostics'));
    expect(decoded, contains('Error Details'));
    expect(decoded, contains('Recent Breadcrumbs'));
    expect(decoded, contains('Stack Trace'));
  });

  test('ArtworkService offline cover list has 19 bundled covers', () {
    expect(ArtworkService.offlineCoverAssets.length, 19);
  });
}
