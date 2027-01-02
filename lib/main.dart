import 'package:flutter/material.dart';
import 'screens/home_screen.dart';
import 'screens/loading_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/latency_monitor.dart';
import 'services/local_account_storage.dart';
import 'services/media_scanner_service.dart';
import 'services/playback_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LatencyMonitor.installGlobalHooks();
  runApp(MeloApp(storage: LocalAccountStorage()));
}

enum _AppStage { loading, onboarding, home }

/// Root widget for the Melo cross-platform open-source music & video player.
class MeloApp extends StatefulWidget {
  const MeloApp({
    super.key,
    required this.storage,
    this.scanner,
    this.playbackController,
    this.customScanRoots,
    this.loadingDuration = const Duration(milliseconds: 1800),
  });

  final LocalAccountStorage storage;
  final MediaScannerService? scanner;
  final PlaybackController? playbackController;
  final List<String>? customScanRoots;
  final Duration loadingDuration;

  @override
  State<MeloApp> createState() => _MeloAppState();
}

class _MeloAppState extends State<MeloApp> {
  _AppStage _stage = _AppStage.loading;
  LocalAccount? _account;

  void _handleLoadingComplete(LocalAccount? existingAccount) {
    setState(() {
      if (existingAccount != null) {
        _account = existingAccount;
        _stage = _AppStage.home;
      } else {
        _stage = _AppStage.onboarding;
      }
    });
  }

  void _handleAccountCreated(LocalAccount account) {
    setState(() {
      _account = account;
      _stage = _AppStage.home;
    });
  }

  void _handleAccountReset() {
    setState(() {
      _account = null;
      _stage = _AppStage.onboarding;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Melo',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _NoScrollbarBehavior(),
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF121212),
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          surface: Color(0xFF282828),
        ),
        useMaterial3: true,
      ),
      home: switch (_stage) {
        _AppStage.loading => LoadingScreen(
            storage: widget.storage,
            loadingDuration: widget.loadingDuration,
            onComplete: _handleLoadingComplete,
          ),
        _AppStage.onboarding => OnboardingScreen(
            storage: widget.storage,
            onAccountCreated: _handleAccountCreated,
          ),
        _AppStage.home => HomeScreen(
            account: _account!,
            storage: widget.storage,
            scanner: widget.scanner,
            playbackController: widget.playbackController,
            customScanRoots: widget.customScanRoots,
            onAccountReset: _handleAccountReset,
          ),
      },
    );
  }
}

class _NoScrollbarBehavior extends MaterialScrollBehavior {
  const _NoScrollbarBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;
}
