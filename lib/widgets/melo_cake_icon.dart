import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Exact animated 16x16-viewBox cake icon matching the user's SVG:
/// rounded cake body, wavy icing, base plate, and 3 flickering candles.
class MeloCakeIcon extends StatefulWidget {
  const MeloCakeIcon({super.key, this.size = 140, this.color = Colors.white});

  final double size;
  final Color color;

  @override
  State<MeloCakeIcon> createState() => _MeloCakeIconState();
}

class _MeloCakeIconState extends State<MeloCakeIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat();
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
        builder: (_, _) => CustomPaint(
          painter: _MeloCakeSvgPainter(
            color: widget.color,
            t: _ctrl.value,
          ),
        ),
      ),
    );
  }
}

class _MeloCakeSvgPainter extends CustomPainter {
  const _MeloCakeSvgPainter({required this.color, required this.t});

  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 16.0;
    Offset p(double x, double y) => Offset(x * s, y * s);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.001 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // 1. Cake body: M2.5 14.5 L2.5 9 C2.5 8.172 3.172 7.5 4 7.5 L11 7.5 C11.828 7.5 12.5 8.172 12.5 9 L12.5 14.5
    final body = Path()
      ..moveTo(2.5 * s, 14.5 * s)
      ..lineTo(2.5 * s, 9.0 * s)
      ..cubicTo(2.5 * s, 8.172 * s, 3.172 * s, 7.5 * s, 4.0 * s, 7.5 * s)
      ..lineTo(11.0 * s, 7.5 * s)
      ..cubicTo(11.828 * s, 7.5 * s, 12.5 * s, 8.172 * s, 12.5 * s, 9.0 * s)
      ..lineTo(12.5 * s, 14.5 * s);
    canvas.drawPath(body, stroke);

    // 2. Wavy icing: M2.5 9.5 C3.5 9.5 3.5 11.5 4.5 11.5 C6 11.5 6 9.5 7.5 9.5 C9 9.5 9 11.5 10.5 11.5 C11.5 11.5 11.5 9.5 12.5 9.5
    final icing = Path()
      ..moveTo(2.5 * s, 9.5 * s)
      ..cubicTo(3.5 * s, 9.5 * s, 3.5 * s, 11.5 * s, 4.5 * s, 11.5 * s)
      ..cubicTo(6.0 * s, 11.5 * s, 6.0 * s, 9.5 * s, 7.5 * s, 9.5 * s)
      ..cubicTo(9.0 * s, 9.5 * s, 9.0 * s, 11.5 * s, 10.5 * s, 11.5 * s)
      ..cubicTo(11.5 * s, 11.5 * s, 11.5 * s, 9.5 * s, 12.5 * s, 9.5 * s);
    canvas.drawPath(icing, stroke);

    // 3. Base plate: M1.5 14.5 L13.5 14.5
    canvas.drawLine(p(1.5, 14.5), p(13.5, 14.5), stroke);

    // 4. Three animated candles at x = 4.5, 7.5, 10.5
    _drawCandle(canvas, s, stroke, x: 4.5, showStart: 0.172, riseEnd: 0.256, dropStart: 0.722, hideAt: 0.789);
    _drawCandle(canvas, s, stroke, x: 7.5, showStart: 0.194, riseEnd: 0.278, dropStart: 0.739, hideAt: 0.806);
    _drawCandle(canvas, s, stroke, x: 10.5, showStart: 0.217, riseEnd: 0.300, dropStart: 0.722, hideAt: 0.789);

    // 5. Three animated flickering flames
    // Left flame (x=4.5): visible 0.311 .. 0.739
    if (t >= 0.311 && t <= 0.739) {
      final scale = _flamePopScale(t, 0.311, 0.35, 0.694, 0.739);
      final sway = math.sin(t * math.pi * 14) * 0.35;
      _drawFlame(canvas, s, fill, cx: 4.5, baseY: 4.0, scale: scale, sway: sway);
    }

    // Right flame (x=10.5): visible 0.450 .. 0.739
    if (t >= 0.450 && t <= 0.739) {
      final scale = _flamePopScale(t, 0.450, 0.489, 0.694, 0.739);
      final sway = math.cos(t * math.pi * 13) * 0.35;
      _drawFlame(canvas, s, fill, cx: 10.5, baseY: 4.0, scale: scale, sway: sway);
    }

    // Center flame (x=7.5): hidden 0.167 .. 0.383, otherwise visible
    if (t < 0.167 || t > 0.383) {
      final double scale;
      final double baseY;
      if (t < 0.167) {
        scale = t < 0.078 ? 1.0 : (1.0 - (t - 0.078) / 0.089).clamp(0.0, 1.0);
        baseY = t < 0.078 ? 6.0 : 6.0 + ((t - 0.078) / 0.089) * 0.6;
      } else if (t < 0.794) {
        scale = _flamePopScale(t, 0.383, 0.422, 0.75, 0.794);
        baseY = 4.0;
      } else {
        final u = ((t - 0.794) / 0.056).clamp(0.0, 1.0);
        scale = 1.0 + 0.1 * (1 - u);
        baseY = 4.0 + u * 2.0;
      }
      final sway = (t > 0.383 && t < 0.794) ? math.sin(t * math.pi * 16) * 0.35 : 0.0;
      _drawFlame(canvas, s, fill, cx: 7.5, baseY: baseY, scale: scale, sway: sway);
    }
  }

  void _drawCandle(
    Canvas canvas,
    double s,
    Paint stroke, {
    required double x,
    required double showStart,
    required double riseEnd,
    required double dropStart,
    required double hideAt,
  }) {
    if (t < showStart || t > hideAt) return;
    double progress;
    if (t < riseEnd) {
      progress = ((t - showStart) / (riseEnd - showStart)).clamp(0.0, 1.0);
    } else if (t <= dropStart) {
      progress = 1.0;
    } else {
      progress = (1.0 - (t - dropStart) / (hideAt - dropStart)).clamp(0.0, 1.0);
    }
    final topY = 7.5 - progress * (7.5 - 5.2);
    canvas.drawLine(Offset(x * s, 7.5 * s), Offset(x * s, topY * s), stroke);
  }

  double _flamePopScale(
    double t,
    double start,
    double peak,
    double fadeStart,
    double end,
  ) {
    if (t < peak) return ((t - start) / (peak - start)).clamp(0.0, 1.0);
    if (t > fadeStart) return (1.0 - (t - fadeStart) / (end - fadeStart)).clamp(0.0, 1.0);
    return 1.0;
  }

  void _drawFlame(
    Canvas canvas,
    double s,
    Paint fill, {
    required double cx,
    required double baseY,
    required double scale,
    required double sway,
  }) {
    if (scale <= 0.02) return;
    final h = 2.6 * scale;
    final w = 0.85 * scale;
    final tipX = (cx + sway * scale) * s;
    final tipY = (baseY - h) * s;
    final leftX = (cx - w) * s;
    final rightX = (cx + w) * s;
    final midY = (baseY - h * 0.35) * s;

    final path = Path()
      ..moveTo(tipX, tipY)
      ..cubicTo(tipX, (baseY - h * 0.65) * s, leftX, midY, leftX, (baseY - w * 0.9) * s)
      ..arcToPoint(
        Offset(rightX, (baseY - w * 0.9) * s),
        radius: Radius.circular(w * s),
        clockwise: false,
      )
      ..cubicTo(rightX, midY, tipX, (baseY - h * 0.65) * s, tipX, tipY)
      ..close();
    canvas.drawPath(path, fill);
  }

  @override
  bool shouldRepaint(covariant _MeloCakeSvgPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.color != color;
}
