import 'dart:math' as math;
import 'dart:ui';

import 'package:biz/components/card_image3d.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter/rendering.dart' show CustomPainter;

import '../zone/zone_paint.dart';

/// 暗牌、整叠牌、抽牌及跨区动画共用一张 59:86 纹理。
class AstralSleeve extends CustomPainter {
  const AstralSleeve();

  static Future<ImageTexture> texture() =>
      CardTextureCache.instance.bakedTexture(AstralSleeve, () async {
        final recorder = PictureRecorder();
        const AstralSleeve().paint(Canvas(recorder), const Size(236, 344));
        final picture = recorder.endRecording();
        try {
          final image = await picture.toImage(236, 344);
          try {
            return await ImageTexture.create(image);
          } finally {
            image.dispose();
          }
        } finally {
          picture.dispose();
        }
      });

  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 236, size.height / 344);
    const r = Rect.fromLTWH(0, 0, 236, 344);
    const center = Offset(118, 172);
    c.drawRect(
      r,
      Paint()
        ..shader = Gradient.radial(
          center,
          210,
          const [
            Color(0xff1b6198),
            Color(0xff101c43),
            Color(0xff060817),
            Color(0xff201a37),
          ],
          const [0, .51, .83, 1],
        ),
    );
    final metal = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..shader = Gradient.linear(
        r.topLeft,
        r.bottomRight,
        const [
          Color(0xff805029),
          Color(0xffffdf93),
          Color(0xffd49454),
          Color(0xfffff6d4),
          Color(0xff855234),
        ],
        const [0, .25, .5, .72, 1],
      );
    for (final distance in [6.0, 14.0]) {
      c.drawPath(
        ArenaArt.cut(r.deflate(distance), 12),
        metal..strokeWidth = distance == 6 ? 5 : 1.5,
      );
    }
    final engraving = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0x8e9dbeff);
    c.translate(center.dx, center.dy);
    for (final sign in [-1.0, 1.0]) {
      c.save();
      c.scale(1, sign);
      c.drawPath(
        Path()
          ..moveTo(-99, 0)
          ..lineTo(0, 147)
          ..lineTo(99, 0),
        metal..strokeWidth = 3,
      );
      for (final edge in [-1.0, 1.0]) {
        c.save();
        c.scale(edge, 1);
        c.drawPath(
          Path()
            ..moveTo(0, 143)
            ..lineTo(85, 87)
            ..lineTo(85, 136)
            ..close(),
          engraving,
        );
        c.drawPath(
          Path()
            ..moveTo(19, 151)
            ..lineTo(96, 151)
            ..lineTo(96, 50)
            ..lineTo(76, 119)
            ..close(),
          metal..strokeWidth = 2,
        );
        ArenaArt.diamond(c, const Offset(87, 137), 9, ArenaArt.gold);
        c.restore();
      }
      c.restore();
    }
    for (final radius in [61.0, 75.0, 82.0]) {
      c.drawCircle(
        Offset.zero,
        radius,
        metal..strokeWidth = radius == 75 ? 4 : 2,
      );
    }
    for (var i = 0; i < 48; i++) {
      c.drawLine(
        const Offset(0, 63),
        Offset(0, i % 4 == 0 ? 82 : 72),
        engraving,
      );
      if (i % 6 == 0) {
        c.drawPath(
          Path()
            ..moveTo(0, 90)
            ..lineTo(14, 16)
            ..lineTo(-14, 16)
            ..close(),
          metal..strokeWidth = 2,
        );
      }
      c.rotate(math.pi / 24);
    }
    ArenaArt.diamond(c, Offset.zero, 57, ArenaArt.gold);
    ArenaArt.diamond(c, Offset.zero, 46, const Color(0xff122755));
    ArenaArt.diamond(c, Offset.zero, 29, ArenaArt.ice);
    c.restore();
  }

  @override
  bool shouldRepaint(AstralSleeve old) => false;
}
