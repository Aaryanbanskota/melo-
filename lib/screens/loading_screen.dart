import 'package:flutter/material.dart';
import '../services/local_account_storage.dart';

/// Initial splash/loading screen displaying the Melo vinyl logo and progress bar.
class LoadingScreen extends StatefulWidget {
  const LoadingScreen({
    super.key,
    required this.storage,
    required this.onComplete,
    this.loadingDuration = const Duration(milliseconds: 1800),
  });

  final LocalAccountStorage storage;
  final void Function(LocalAccount? existingAccount) onComplete;
  final Duration loadingDuration;

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progressAnimation;
  LocalAccount? _loadedAccount;
  bool _storageDone = false;
  bool _animationDone = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.loadingDuration,
    );
    _progressAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _animationDone = true;
        _tryFinish();
      }
    });

    _controller.forward();
    _loadAccount();
  }

  Future<void> _loadAccount() async {
    final account = await widget.storage.loadAccount();
    if (!mounted) return;
    _loadedAccount = account;
    _storageDone = true;
    _tryFinish();
  }

  void _tryFinish() {
    if (_storageDone && _animationDone && !_navigated && mounted) {
      _navigated = true;
      widget.onComplete(_loadedAccount);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF212121),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  Image.asset(
                    'assets/images/melo_logo.png',
                    width: 240,
                    height: 240,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'MELO',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const Spacer(flex: 3),
                  AnimatedBuilder(
                    animation: _progressAnimation,
                    builder: (context, _) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: _progressAnimation.value,
                          minHeight: 10,
                          backgroundColor: const Color(0xFF3A3A3A),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
