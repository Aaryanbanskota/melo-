import 'package:flutter/material.dart';

/// Lightweight 3-bar animated equalizer indicator for active playback rows.
class MiniEqualizer extends StatefulWidget {
  const MiniEqualizer({
    super.key,
    required this.isPlaying,
    this.color = const Color(0xFF1DB954),
    this.size = 16,
  });

  final bool isPlaying;
  final Color color;
  final double size;

  @override
  State<MiniEqualizer> createState() => _MiniEqualizerState();
}

class _MiniEqualizerState extends State<MiniEqualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    if (widget.isPlaying) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant MiniEqualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.isPlaying && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) {
          final v = _ctrl.value;
          final h1 = widget.isPlaying ? 0.35 + 0.65 * v : 0.4;
          final h2 = widget.isPlaying ? 0.95 - 0.55 * v : 0.7;
          final h3 = widget.isPlaying ? 0.45 + 0.55 * (1 - v) : 0.35;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _bar(h1),
              _bar(h2),
              _bar(h3),
            ],
          );
        },
      ),
    );
  }

  Widget _bar(double factor) {
    return Container(
      width: widget.size * 0.22,
      height: widget.size * factor,
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
