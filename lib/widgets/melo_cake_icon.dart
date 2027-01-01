import 'package:flutter/material.dart';

/// Exact vector-style 5-candle dripping-icing birthday cake icon matching the Figma design.
class MeloCakeIcon extends StatelessWidget {
  const MeloCakeIcon({super.key, this.size = 140, this.color = Colors.white});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MeloCakePainter(color)),
    );
  }
}

class _MeloCakePainter extends CustomPainter {
  const _MeloCakePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round;

    final bgCut = Paint()
      ..color = const Color(0xFF1E1E1E)
      ..style = PaintingStyle.fill;

    // 1. Plate oval at bottom
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.85),
        width: w * 0.78,
        height: h * 0.16,
      ),
      fill,
    );

    // 2. Cake base body (dark/cutout lower tier with white outline or solid contrast)
    final bodyRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.19, h * 0.53, w * 0.62, h * 0.29),
      bottomLeft: Radius.circular(w * 0.08),
      bottomRight: Radius.circular(w * 0.08),
    );
    canvas.drawRRect(bodyRect, bgCut);
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.024,
    );

    // 3. Top icing oval + dripping scallops
    final icingTop = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.50),
      width: w * 0.64,
      height: h * 0.18,
    );
    canvas.drawOval(icingTop, fill);

    // Dripping icing scallops along the front edge
    final dripPath = Path()..moveTo(w * 0.18, h * 0.51);
    const drips = 5;
    final startX = w * 0.18;
    final span = w * 0.64;
    final step = span / drips;
    for (int i = 0; i < drips; i++) {
      final x0 = startX + i * step;
      final xm = x0 + step * 0.5;
      final x1 = x0 + step;
      final depth = (i % 2 == 0) ? h * 0.67 : h * 0.62;
      dripPath.quadraticBezierTo(xm, depth, x1, h * 0.52);
    }
    dripPath.lineTo(w * 0.82, h * 0.49);
    dripPath.lineTo(w * 0.18, h * 0.49);
    dripPath.close();
    canvas.drawPath(dripPath, fill);

    // Swirl line on top of icing
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.50),
        width: w * 0.34,
        height: h * 0.09,
      ),
      0.2,
      4.5,
      false,
      Paint()
        ..color = const Color(0xFF1E1E1E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.018
        ..strokeCap = StrokeCap.round,
    );

    // 4. Five candles + flames arranged across the top
    final candlePositions = <Offset>[
      Offset(w * 0.28, h * 0.46),
      Offset(w * 0.39, h * 0.51),
      Offset(w * 0.50, h * 0.43),
      Offset(w * 0.61, h * 0.51),
      Offset(w * 0.72, h * 0.46),
    ];

    for (final base in candlePositions) {
      final cw = w * 0.042;
      final ch = h * 0.16;
      final candleRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(base.dx - cw / 2, base.dy - ch, cw, ch),
        Radius.circular(cw * 0.3),
      );
      canvas.drawRRect(candleRect, bgCut);
      canvas.drawRRect(candleRect, stroke);

      // Flame teardrop above candle
      final fy = base.dy - ch - h * 0.015;
      final flame = Path()
        ..moveTo(base.dx, fy - h * 0.065)
        ..quadraticBezierTo(
          base.dx + cw * 0.65,
          fy - h * 0.02,
          base.dx,
          fy,
        )
        ..quadraticBezierTo(
          base.dx - cw * 0.65,
          fy - h * 0.02,
          base.dx,
          fy - h * 0.065,
        )
        ..close();
      canvas.drawPath(flame, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _MeloCakePainter oldDelegate) =>
      oldDelegate.color != color;
}
