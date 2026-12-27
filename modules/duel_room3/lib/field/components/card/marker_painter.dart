import 'package:flutter/material.dart';

/// 屏幕手牌和场上贴图共用同一套标记。空序号代表可发动提醒。
class MarkerPainter extends CustomPainter {
  const MarkerPainter.alert() : sequence = null, negated = false;
  const MarkerPainter.chain(this.sequence, {this.negated = false});

  final int? sequence;
  final bool negated;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    if (side <= 0) return;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(side / 100);
    final ink = Paint();
    const center = Offset.zero;
    const dark = Color(0xFF061020);
    canvas.drawCircle(center, 49, ink..color = dark);
    if (sequence == null) {
      canvas.drawCircle(center, 43, ink..color = const Color(0xFFFFE2C4));
      canvas.drawCircle(
        center,
        36,
        ink
          ..shader = const RadialGradient(
            center: Alignment(-.35, -.45),
            radius: .85,
            colors: [Color(0xFFFF9580), Color(0xFFFF233D), Color(0xFFAE0026)],
          ).createShader(const Rect.fromLTWH(-36, -36, 72, 72)),
      );
      canvas.drawCircle(
        const Offset(-11, -14),
        8,
        Paint()..color = Colors.white,
      );
    } else {
      final accent = negated
          ? const Color(0xFFFF5266)
          : const Color(0xFF45F4FF);
      canvas.drawCircle(center, 44, ink..color = accent);
      canvas.drawCircle(center, 37, ink..color = dark);
      final label = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: '$sequence',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 62,
            height: 1,
            color: negated ? const Color(0xFFFFBFCA) : Colors.white,
          ),
        ),
      )..layout();
      final scale = (61 / label.width).clamp(0.0, 1.0);
      canvas.save();
      canvas.scale(scale);
      label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
      label.dispose();
      canvas.restore();
      if (negated) {
        canvas.drawLine(
          const Offset(-30, 30),
          const Offset(30, -30),
          ink
            ..color = accent
            ..strokeWidth = 7,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(MarkerPainter oldDelegate) =>
      sequence != oldDelegate.sequence || negated != oldDelegate.negated;
}
