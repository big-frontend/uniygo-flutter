import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../field/components/zone/zone_paint.dart';

/// 镶边、凹槽与切角跟随面板实际尺寸，内部内容仍独立响应触控。
class AstralFrame extends StatelessWidget {
  const AstralFrame({
    super.key,
    required this.child,
    this.color = ArenaArt.steel,
    this.highlight = false,
    this.cut = 9,
    this.padding = EdgeInsets.zero,
  });
  final Widget child;
  final Color color;
  final bool highlight;
  final double cut;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _FramePainter(color, highlight, cut),
    child: Padding(padding: padding, child: child),
  );
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.color, this.highlight, this.cut);
  final Color color;
  final bool highlight;
  final double cut;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 4) return;
    final r = (Offset.zero & size).deflate(1);
    final d = math.min(cut, r.shortestSide / 3);
    final border = ArenaArt.cut(r, d);
    canvas.drawShadow(border, Colors.black, 6, true);
    final base = Color.lerp(
      const Color(0xf5071022),
      color,
      highlight ? .42 : .13,
    )!;
    canvas.drawPath(
      border,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            base,
            const Color(0xf30b1428),
            const Color(0xf0060b1b),
            base,
          ],
          stops: const [0, .46, .8, 1],
        ).createShader(r),
    );
    canvas.drawPath(
      border,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = highlight ? 1.6 : 1
        ..shader = LinearGradient(
          colors: [
            color,
            color.withValues(alpha: .28),
            highlight ? Colors.white : color.withValues(alpha: .7),
            color,
          ],
          stops: const [0, .35, .85, 1],
        ).createShader(r),
    );
    final w = (r.width - 2 * d) * .27;
    final beam = Paint()
      ..color = highlight ? Colors.white : color
      ..strokeWidth = 1.7;
    canvas.drawLine(Offset(r.left + d, 1), Offset(r.left + d + w, 1), beam);
    canvas.drawLine(
      Offset(r.right - d, r.bottom),
      Offset(r.right - d - w, r.bottom),
      beam,
    );
    if (r.height > 95) {
      canvas.drawPath(
        ArenaArt.cut(r.deflate(5), d * .8),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color.withValues(alpha: .21),
      );
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      color != old.color || highlight != old.highlight || cut != old.cut;
}

/// 同一枚带翼晶徽用于席位、生命值与入场仪式。
class DuelCrest extends StatelessWidget {
  const DuelCrest({super.key, required this.color, required this.size});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _CrestPainter(color)),
  );
}

class _CrestPainter extends CustomPainter {
  const _CrestPainter(this.color);
  final Color color;

  @override
  void paint(Canvas c, Size size) {
    c.translate(size.width / 2, size.height / 2);
    c.scale(size.shortestSide / 100);
    const circle = Rect.fromLTRB(-50, -50, 50, 50);
    c.drawCircle(
      Offset.zero,
      50,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: .72), color.withValues(alpha: 0)],
        ).createShader(circle),
    );
    final metal = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xffc0864b),
        Color(0xfffff6d5),
        Color(0xff98633c),
        Color(0xfff0cd81),
      ],
    ).createShader(circle);
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..shader = metal
      ..strokeWidth = 2;
    c.drawCircle(Offset.zero, 36, rim);
    c.drawCircle(Offset.zero, 32, rim..strokeWidth = .75);
    final crystal = Path()
      ..moveTo(0, -45)
      ..lineTo(21, 0)
      ..lineTo(0, 47)
      ..lineTo(-21, 0)
      ..close();
    c.drawPath(crystal, Paint()..color = const Color(0xff081327));
    c.drawPath(crystal, rim..strokeWidth = 2);
    for (final direction in [-1.0, 1.0]) {
      c.save();
      c.scale(direction, 1);
      for (var i = 0; i < 3; i++) {
        final y = i * 11.0;
        final x = 50 - i * 6.0;
        final wing = Path()
          ..moveTo(13, y - 10)
          ..lineTo(x, y - 24)
          ..lineTo(x - 12, y - 7)
          ..lineTo(13, y + 3)
          ..close();
        c.drawPath(wing, Paint()..shader = metal);
        c.drawLine(
          Offset(14, y + 2),
          Offset(x - 12, y - 7),
          Paint()
            ..strokeWidth = 2
            ..color = const Color(0xff182337),
        );
      }
      c.restore();
    }
    ArenaArt.diamond(c, Offset.zero, 25, color);
    c.drawPath(
      Path()
        ..moveTo(-12, 0)
        ..lineTo(12, 0)
        ..lineTo(0, 8)
        ..close(),
      Paint()..color = Colors.white38,
    );
    ArenaArt.diamond(c, Offset.zero, 7, Colors.white);
  }

  @override
  bool shouldRepaint(_CrestPainter old) => color != old.color;
}
