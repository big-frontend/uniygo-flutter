import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../components/zone/zone_paint.dart';

/// 火花沿场地外缘上升。重绘与相机、HUD、手牌及命中层隔离。
class CyberOverlay extends StatefulWidget {
  const CyberOverlay({super.key});

  @override
  State<CyberOverlay> createState() => _CyberOverlayState();
}

class _CyberOverlayState extends State<CyberOverlay>
    with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  )..repeat();
  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(child: CustomPaint(painter: _Dust(_loop))),
  );
}

class _Dust extends CustomPainter {
  _Dust(this.loop) : super(repaint: loop);
  final Animation<double> loop;
  @override
  void paint(Canvas c, Size size) {
    final scale = size.shortestSide / 540;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 74; i++) {
      final t = (i * .618 + loop.value * (1 + i % 3)) % 1;
      final x =
          (i * 53 % 101) / 101 * .22 + .018 * math.sin(t * math.pi * 2 + i);
      final p = Offset(
        size.width * (i.isEven ? x : 1 - x),
        size.height * (1 - t),
      );
      final r = (.6 + i % 4 * .3) * scale;
      final alpha = math.sin(t * math.pi) * .83;
      final color = i % 5 == 0
          ? ArenaArt.gold
          : i.isEven
          ? ArenaArt.ice
          : ArenaArt.rose;
      c.drawCircle(
        p,
        r * 2,
        paint..color = color.withValues(alpha: alpha * .09),
      );
      c.drawLine(
        p,
        p + Offset(r * .54, -r * 1.7),
        paint
          ..color = color.withValues(alpha: alpha)
          ..strokeWidth = r,
      );
    }
  }

  @override
  bool shouldRepaint(_Dust old) => loop != old.loop;
}
