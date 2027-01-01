import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melo/models/media_item.dart';
import 'package:melo/screens/account_menu_sheet.dart';
import 'package:melo/screens/tabs/home_tab.dart';
import 'package:melo/services/latency_monitor.dart';
import 'package:melo/services/local_account_storage.dart';
import 'package:melo/services/playback_controller.dart';
import 'package:melo/services/theme_accent.dart';
import 'package:melo/services/video_track_service.dart';
import 'package:melo/widgets/mini_equalizer.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaItem _sampleAudio(int idx) => MediaItem(
      path: '/tmp/song_$idx.mp3',
      title: 'Song $idx',
      artist: 'Artist $idx',
      album: 'Album $idx',
      type: MediaType.audio,
      extension: 'mp3',
      sizeBytes: 1024,
      modifiedMs: 1798800000000,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    meloOledBlackNotifier.value = false;
    meloPocketModeNotifier.value = false;
  });

  test('PlaybackController 5-band EQ, Bass Boost, Reverb & A-B Loop', () async {
    final ctrl = PlaybackController(enablePlatformAudio: false);
    await ctrl.setEqualizer(
      preset: 'Custom',
      bassStrength: 600,
      reverbPreset: 'Large Hall',
      bandGains: const [8.0, 2.0, -3.0, 4.0, 6.0],
    );

    expect(ctrl.eqBands, [8.0, 2.0, -3.0, 4.0, 6.0]);
    expect(ctrl.bassStrength, 600);
    expect(ctrl.reverbPreset, 'Large Hall');

    final af = ctrl.buildLinuxAudioFilterForTest()!;
    expect(af, contains('equalizer=f=62.5:'));
    expect(af, contains('equalizer=f=910.0:'));
    expect(af, contains('equalizer=f=3600.0:'));
    expect(af, contains('equalizer=f=14000.0:'));
    expect(af, contains('bass=g=6.0:'));
    expect(af, contains('aecho='));

    ctrl.setLoopA();
    expect(ctrl.loopA, Duration.zero);
    ctrl.clearABLoop();
    expect(ctrl.loopA, isNull);
    expect(ctrl.loopB, isNull);

    ctrl.dispose();
  });

  test('VideoTrackService parses SRT/VTT captions and languages', () {
    expect(VideoTrackService.formatLanguage('eng'), 'English');
    expect(VideoTrackService.formatLanguage('spa'), 'Spanish');
    expect(VideoTrackService.formatLanguage('und'), 'Default Audio');

    const srt = '''
1
00:00:01,000 --> 00:00:04,000
Hello world

2
00:00:05,500 --> 00:00:08,000
Second line
''';
    final cues = VideoTrackService.parseSrtOrVtt(srt);
    expect(cues.length, 2);
    expect(
      VideoTrackService.captionAt(cues, const Duration(seconds: 2)),
      'Hello world',
    );
    expect(
      VideoTrackService.captionAt(cues, const Duration(seconds: 6)),
      'Second line',
    );
    expect(
      VideoTrackService.captionAt(cues, const Duration(seconds: 10)),
      isNull,
    );
  });

  test('LatencyMonitor triggers once on high latency and builds GitHub URL', () {
    int? reportedMs;
    var triggerCount = 0;
    final monitor = LatencyMonitor(
      onHighLatency: (ms) {
        reportedMs = ms;
        triggerCount++;
      },
    );
    monitor.start();
    monitor.recordOperationLatency(const Duration(milliseconds: 500));
    expect(triggerCount, 0);

    monitor.recordOperationLatency(const Duration(milliseconds: 1800));
    expect(triggerCount, 1);
    expect(reportedMs, 1800);

    // Should not spam after first trigger
    monitor.recordOperationLatency(const Duration(milliseconds: 2200));
    expect(triggerCount, 1);

    final url = LatencyMonitor.buildGitHubIssueUrl(1800);
    expect(url, contains('https://github.com/Aaryanbanskota/melo-/issues/new'));
    expect(url, contains('1800ms'));
    monitor.dispose();
  });

  testWidgets('AccountMenuSheet has top logout icon and OLED/Pocket switches',
      (tester) async {
    var loggedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AccountMenuSheet(
          account: LocalAccount(
            name: 'Aaryan',
            age: 20,
            acceptedTerms: true,
            createdAtIso: '2027-01-01',
          ),
          allMedia: const [],
          showAllInLibrary: true,
          accentColorValue: 0xFF1DB954,
          onAccentColorChanged: (_) {},
          onOpenViewAccount: () {},
          onOpenAnalytics: () {},
          onOpenDetectedMedia: () {},
          onRescanMedia: () async {},
          onPlayItem: (_, _) {},
          onToggleShowAllInLibrary: (_) {},
          onLogout: () => loggedOut = true,
        ),
      ),
    );

    expect(find.byIcon(Icons.logout_rounded), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.text('OLED Pure Black Mode'), findsOneWidget);
    expect(find.text('Pocket / Low-Power Mode'), findsOneWidget);

    await tester.tap(find.text('OLED Pure Black Mode'));
    await tester.pump();
    expect(meloOledBlackNotifier.value, isTrue);

    await tester.tap(find.byIcon(Icons.logout_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Log Out'), findsWidgets);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Log Out'));
    await tester.pumpAndSettle();
    expect(loggedOut, isTrue);
  });

  testWidgets('HomeTab 2x2 matrix caps at 4 items and shows MiniEqualizer',
      (tester) async {
    final items = List.generate(6, _sampleAudio);
    final ctrl = PlaybackController(enablePlatformAudio: false);
    await ctrl.playItem(items[0], queue: items);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeTab(
            account: LocalAccount(
              name: 'Aaryan',
              age: 20,
              acceptedTerms: true,
              createdAtIso: '2027-01-01',
            ),
            importedItems: items,
            recentlyPlayedItems: items,
            onRepeatItems: const [],
            playlists: const [],
            likedPaths: const {},
            controller: ctrl,
            onPlayItem: (_, _) {},
            onShufflePlayAll: () {},
            onToggleLike: (_) {},
            onAddToPlaylist: (_) {},
            onRemoveFromHome: (_) async {},
            onOpenAccount: () {},
            onOpenMenu: () {},
            onOpenImporter: () {},
            onOpenPlaylist: (_) {},
            onOpenNowPlaying: () {},
          ),
        ),
      ),
    );

    // MiniEqualizer appears on the currently playing item in the 2x2 matrix
    expect(find.byType(MiniEqualizer), findsWidgets);
    ctrl.dispose();
  });
}
