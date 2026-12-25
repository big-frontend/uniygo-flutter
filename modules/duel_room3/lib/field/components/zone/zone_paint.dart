import 'dart:math' as math;
import 'dart:ui';

import '../../models/field_layout.dart';

Future<Image> paintZoneField({int width = 1400, int height = 1000}) async {
  final recorder = PictureRecorder();
  ArenaArt.floor(Canvas(recorder), Size(width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

/// 同一份画稿用于 Flame 的场地纹理和兼容渲染器的透视平面。每格 200 单位。
abstract final class ArenaArt {
  static const ice = Color(0xff64eaff);
  static const rose = Color(0xffff6688);
  static const gold = Color(0xffffd78d);
  static const steel = Color(0xff91a8ca);
  static const _ink = Color(0xff040a18);
  static const _rim = [
    Color(0xff604527),
    Color(0xffffe2a4),
    Color(0xff8a6944),
    Color(0xfff7e7bc),
    Color(0xff71502f),
  ];

  static Color accent(ZoneSlot3D slot) => slot.role == ZoneRole.extraMonster
      ? gold
      : slot.side == FieldSide.self
      ? ice
      : rose;

  static Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..color = color;

  static void _light(Canvas c, Offset center, double r, Color color) {
    c.drawCircle(
      center,
      r,
      Paint()
        ..shader = Gradient.radial(center, r, [
          color,
          color.withValues(alpha: 0),
        ]),
    );
  }

  static Path cut(Rect r, double d) => Path()
    ..moveTo(r.left + d, r.top)
    ..lineTo(r.right - d, r.top)
    ..lineTo(r.right, r.top + d)
    ..lineTo(r.right, r.bottom - d)
    ..lineTo(r.right - d, r.bottom)
    ..lineTo(r.left + d, r.bottom)
    ..lineTo(r.left, r.bottom - d)
    ..lineTo(r.left, r.top + d)
    ..close();

  static void diamond(Canvas c, Offset center, double radius, Color color) {
    final path = Path()
      ..moveTo(0, -radius)
      ..lineTo(radius * .68, 0)
      ..lineTo(0, radius)
      ..lineTo(-radius * .68, 0)
      ..close();
    c.save();
    c.translate(center.dx, center.dy);
    c.drawPath(
      path,
      Paint()
        ..shader = Gradient.linear(
          Offset(0, -radius),
          Offset(radius * .3, radius),
          [const Color(0xffffffff), color, Color.lerp(_ink, color, .45)!],
          const [0, .42, 1],
        ),
    );
    c.drawPath(
      Path()
        ..moveTo(0, -radius)
        ..lineTo(0, radius)
        ..lineTo(-radius * .68, 0)
        ..close(),
      Paint()..color = const Color(0x4fffffff),
    );
    c.drawPath(path, _stroke(color, radius * .07));
    c.restore();
  }

  /// 下层金属外壳。沿边分段的发光槽与四个投光晶体随镜头一起移动。
  static void chassis(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 1600, size.height / 1200);
    const base = Rect.fromLTRB(68, 75, 1532, 1125);
    for (final (r, color, width) in [
      (base.inflate(7), _ink, 14.0),
      (base.inflate(4), steel, 2.0),
      (base, const Color(0xff273147), 8.0),
      (base.deflate(11), gold, 3.0),
    ]) {
      c.drawPath(cut(r, 36), _stroke(color, width));
    }
    c.drawPath(
      cut(base.deflate(2), 34),
      Paint()
        ..shader = Gradient.linear(
          base.topLeft,
          base.bottomRight,
          const [
            Color(0xff101b33),
            Color(0xff41567c),
            _ink,
            Color(0xff344b72),
            _ink,
          ],
          const [0, .25, .5, .75, 1],
        ),
    );
    c.drawPath(
      cut(base.deflate(5), 34),
      _stroke(gold, 5)
        ..shader = Gradient.linear(base.topLeft, base.bottomRight, _rim, const [
          0,
          .22,
          .5,
          .82,
          1,
        ]),
    );
    c.drawPath(cut(base.deflate(18), 16), _stroke(_ink, 9));
    for (final side in [-1, 1]) {
      final color = side < 0 ? rose : ice;
      for (final x in [-1, 1]) {
        c.save();
        c.translate(800, 600);
        c.scale(x.toDouble(), side.toDouble());
        for (var i = 0; i < 3; i++) {
          final a = Offset(6 + i * 220, 510);
          final b = a + const Offset(204, 0);
          c.drawLine(
            a,
            b,
            _stroke(color, 13)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
          );
          c.drawLine(a, b, _stroke(color, 5));
          c.drawLine(a, b, _stroke(const Color(0xfff8ffff), 2));
        }
        for (var i = 0; i < 5; i++) {
          final a = Offset(713, i * 91 + 12);
          c.drawLine(a, a + const Offset(0, 74), _stroke(_ink, 15));
          c.drawLine(a, a + const Offset(0, 74), _stroke(color, 7));
          c.drawLine(
            a,
            a + const Offset(0, 74),
            _stroke(const Color(0xffedffff), 2),
          );
        }
        c.drawPath(
          Path()
            ..moveTo(562, 521)
            ..lineTo(660, 499)
            ..lineTo(700, 422)
            ..lineTo(729, 476)
            ..lineTo(700, 521)
            ..close(),
          Paint()
            ..shader = Gradient.linear(
              const Offset(650, 460),
              const Offset(712, 518),
              _rim,
              const [0, .22, .5, .82, 1],
            ),
        );
        const gem = Offset(703, 494);
        _light(c, gem, 82, color.withValues(alpha: .72));
        diamond(c, gem, 29, color);
        c.restore();
      }
    }
    c.restore();
  }

  static void floor(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 1400, size.height / 1000);
    const field = Rect.fromLTWH(0, 0, 1400, 1000);
    c.clipRect(field);
    c.drawRect(
      field,
      Paint()
        ..shader = Gradient.linear(
          field.topCenter,
          field.bottomCenter,
          const [
            Color(0xff361c35),
            Color(0xff19192e),
            Color(0xff0a1327),
            Color(0xff152a44),
            Color(0xff0a2843),
          ],
          const [0, .28, .5, .72, 1],
        ),
    );
    for (final (y, color) in [(0.0, rose), (1000.0, ice)]) {
      _light(c, Offset(700, y), 570, color.withValues(alpha: .17));
      for (final x in [0.0, 1400.0]) {
        _light(c, Offset(x, y), 390, color.withValues(alpha: .25));
      }
    }
    // 星盘和刻度只烘焙一次。
    c.save();
    c.translate(700, 500);
    for (final r in [90.0, 96.0, 304.0, 335.0, 340.0, 478.0, 490.0]) {
      c.drawCircle(Offset.zero, r, _stroke(gold.withValues(alpha: .22), 2));
    }
    for (var i = 0; i < 120; i++) {
      c.drawLine(
        const Offset(0, 307),
        Offset(0, i % 5 == 0 ? 333 : 317),
        _stroke(gold.withValues(alpha: .4), 2),
      );
      if (i % 10 == 0) {
        c.drawLine(
          const Offset(0, 343),
          const Offset(294, -170),
          _stroke(gold.withValues(alpha: .2), 2),
        );
        c.drawLine(
          const Offset(0, 347),
          const Offset(0, 475),
          _stroke(steel.withValues(alpha: .2), 2),
        );
      }
      c.rotate(math.pi / 60);
    }
    c.restore();
    for (final y in [200.0, 400.0, 600.0, 800.0]) {
      final color = y < 500 ? rose : ice;
      c.drawLine(Offset(0, y), Offset(1400, y), _stroke(_ink, 8));
      c.drawLine(
        Offset(0, y),
        Offset(1400, y),
        _stroke(color.withValues(alpha: .55), 2),
      );
      for (var col = 1; col < 7; col++) {
        diamond(c, Offset(col * 200, y), 7, gold);
      }
    }
    for (var col = 1; col < 7; col++) {
      final x = col * 200.0;
      c.drawLine(
        Offset(x, 0),
        Offset(x, 1000),
        _stroke(steel.withValues(alpha: .21), 1.5),
      );
    }
    for (final side in [-1, 1]) {
      c.save();
      c.translate(700, 500);
      c.scale(side.toDouble(), 1);
      for (var i = 0; i < 3; i++) {
        final x = 369.0 + i * 27;
        c.drawPath(
          Path()
            ..moveTo(x + 43, -29)
            ..lineTo(x, 0)
            ..lineTo(x + 43, 29)
            ..lineTo(x + 15, 0)
            ..close(),
          Paint()..color = gold.withValues(alpha: .85 - i * .23),
        );
      }
      c.drawLine(const Offset(82, 0), const Offset(368, 0), _stroke(gold, 2));
      c.restore();
    }
    _light(c, field.center, 150, gold.withValues(alpha: .18));
    c.drawCircle(field.center, 83, Paint()..color = _ink);
    for (final r in [74.0, 83.0]) {
      c.drawCircle(
        field.center,
        r,
        _stroke(gold, 3)
          ..shader = Gradient.linear(
            const Offset(700, 410),
            const Offset(700, 590),
            _rim,
            const [0, .22, .5, .82, 1],
          ),
      );
    }
    for (var i = 0; i < 4; i++) {
      final angle = i * math.pi / 2;
      diamond(c, field.center + Offset.fromDirection(angle, 83), 11, gold);
    }
    c.drawRect(field.deflate(1), _stroke(gold.withValues(alpha: .7), 2));
    c.restore();
  }

  static void socket(Canvas c, Size size, ZoneSlot3D slot) {
    final color = accent(slot);
    final r = Offset.zero & size;
    final u = size.height / 180;
    c.drawRect(
      r,
      Paint()
        ..shader = Gradient.linear(
          r.topLeft,
          r.bottomRight,
          [
            Color.lerp(_ink, color, .19)!,
            const Color(0xff10182a),
            const Color(0xff0a1021),
            Color.lerp(_ink, color, .15)!,
          ],
          const [0, .3, .75, 1],
        ),
    );
    c.drawRect(r.deflate(2 * u), _stroke(color.withValues(alpha: .48), 3 * u));
    c.drawPath(
      cut(r.deflate(7 * u), 12 * u),
      _stroke(color.withValues(alpha: .28), 1.6 * u),
    );
    for (final x in [-1, 1]) {
      for (final y in [-1, 1]) {
        c.save();
        c.translate(r.center.dx, r.center.dy);
        c.scale(x * u, y * u);
        c.translate(-r.width / (2 * u), -90);
        c.drawPath(
          Path()
            ..moveTo(0, 32)
            ..lineTo(0, 0)
            ..lineTo(32, 0)
            ..lineTo(7, 7)
            ..close(),
          Paint()..color = color,
        );
        c.restore();
      }
    }
    _light(c, r.center, size.width * .45, color.withValues(alpha: .075));
    diamond(
      c,
      r.center - Offset(0, 49 * u),
      6 * u,
      color.withValues(alpha: .62),
    );
    c.drawLine(
      r.center + Offset(-14 * u, 49 * u),
      r.center + Offset(14 * u, 49 * u),
      _stroke(color.withValues(alpha: .5), 2 * u),
    );
  }
}
