import 'package:flutter/material.dart';

/// Smooth slide + fade page route for premium navigation transitions.
PageRouteBuilder<T> meloSmoothRoute<T>(
  Widget page, {
  Offset beginOffset = const Offset(0.06, 0),
}) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: beginOffset,
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Tactile scale-on-press wrapper so buttons and cards feel responsive and premium.
class ScaleTap extends StatefulWidget {
  const ScaleTap({
    super.key,
    required this.child,
    required this.onTap,
    this.scaleDown = 0.96,
  });

  final Widget child;
  final VoidCallback onTap;
  final double scaleDown;

  @override
  State<ScaleTap> createState() => _ScaleTapState();
}

class _ScaleTapState extends State<ScaleTap> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? widget.scaleDown : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Reusable swipe-right or pull-down gesture wrapper to dismiss full-screen pages.
class MeloSwipeDismissWrapper extends StatefulWidget {
  const MeloSwipeDismissWrapper({
    super.key,
    required this.child,
    this.onDismiss,
  });

  final Widget child;
  final VoidCallback? onDismiss;

  @override
  State<MeloSwipeDismissWrapper> createState() =>
      _MeloSwipeDismissWrapperState();
}

class _MeloSwipeDismissWrapperState extends State<MeloSwipeDismissWrapper> {
  double _dx = 0;
  double _dy = 0;

  void _dismiss() {
    if (widget.onDismiss != null) {
      widget.onDismiss!();
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) {
        if (d.delta.dx > 0 || _dx > 0) {
          setState(() => _dx = (_dx + d.delta.dx).clamp(0.0, 360.0));
        }
      },
      onHorizontalDragEnd: (d) {
        if (_dx > 85 || (d.primaryVelocity ?? 0) > 450) {
          _dismiss();
        } else {
          setState(() => _dx = 0);
        }
      },
      onVerticalDragUpdate: (d) {
        if (d.delta.dy > 0 || _dy > 0) {
          setState(() => _dy = (_dy + d.delta.dy).clamp(0.0, 360.0));
        }
      },
      onVerticalDragEnd: (d) {
        if (_dy > 95 || (d.primaryVelocity ?? 0) > 480) {
          _dismiss();
        } else {
          setState(() => _dy = 0);
        }
      },
      child: AnimatedContainer(
        duration: (_dx == 0 && _dy == 0)
            ? const Duration(milliseconds: 200)
            : Duration.zero,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(_dx, _dy, 0),
        child: widget.child,
      ),
    );
  }
}
