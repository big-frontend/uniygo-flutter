import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../components/zone/zone_paint.dart';

/// 环境延伸到刘海与系统手势区。较方的窗口从上下补光，保留两侧晶簇。
class ArenaBackdrop extends StatelessWidget {
  const ArenaBackdrop({super.key});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: LayoutBuilder(
      builder: (_, box) {
        final narrow = box.maxWidth < box.maxHeight * 1.8;
        Widget sky(BoxFit fit) => Image.asset(
          'assets/astral_rift.png',
          package: 'duel_room3',
          fit: fit,
          excludeFromSemantics: true,
          // 单独运行本模块时 Flutter 把包资源直接放在根目录。
          errorBuilder: (_, _, _) => Image.asset(
            'assets/astral_rift.png',
            fit: fit,
            excludeFromSemantics: true,
          ),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            sky(BoxFit.cover),
            if (narrow)
              Center(
                child: AspectRatio(
                  aspectRatio: 1.8,
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black,
                        Colors.black,
                        Colors.transparent,
                      ],
                      stops: [0, .2, .8, 1],
                    ).createShader(rect),
                    child: sky(BoxFit.cover),
                  ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x95030918),
                    Color(0x48030918),
                    Color(0x36030918),
                    Color(0x95030918),
                  ],
                  stops: [0, .27, .66, 1],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class ArenaCompass extends CustomPainter {
  const ArenaCompass();
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.translate(size.width / 2, size.height / 2);
    final r = size.shortestSide * .42;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x42ffe0aa);
    for (final factor in [.74, .78, 1.0, 1.05, 1.08]) {
      c.drawCircle(Offset.zero, r * factor, paint);
    }
    for (var i = 0; i < 144; i++) {
      c.drawLine(
        Offset(0, r),
        Offset(0, r * (i % 6 == 0 ? 1.05 : 1.014)),
        paint,
      );
      if (i % 12 == 0) {
        ArenaArt.diamond(c, Offset(0, r * 1.05), r * .023, ArenaArt.gold);
        c.drawLine(Offset(0, r * .78), Offset(r * .74, -r * .24), paint);
      }
      c.rotate(math.pi / 72);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(ArenaCompass old) => false;
}
