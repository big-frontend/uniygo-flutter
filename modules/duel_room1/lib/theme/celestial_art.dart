import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'duel_theme.dart';

/// The same engraved dial is used in Flutter and in the Flame playmat.
/// Keep all the tiny markings in the static layer, away from animated widgets.
abstract final class CelestialArt {
  static const _tau = math.pi * 2;

  static void star(Canvas canvas, Offset center, double r, Paint paint) {
    canvas.drawPath(starPath(center, r), paint);
  }

  static Path starPath(Offset center, double r) {
    final path = Path();
    for (int i = 0; i < 8; i++) {
      final p =
          center + Offset.fromDirection(i * _tau / 8, i.isEven ? r : r * .24);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  static void dial(Canvas canvas, Offset center, double r, Color color) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = color;
    for (final k in [.67, .70, .88, .925, .976, 1.0]) {
      pen.strokeWidth = k == .925 ? 1.45 : .65;
      canvas.drawCircle(Offset.zero, r * k, pen);
    }
    final dot = Paint()..color = color;
    final ticks = Path();
    for (int i = 0; i < 240; i++) {
      final v = Offset.fromDirection(i * _tau / 240);
      final start =
          v *
          (r *
              (i % 10 == 0
                  ? .925
                  : i % 5 == 0
                  ? .94
                  : .958));
      final end = v * (r * .976);
      ticks
        ..moveTo(start.dx, start.dy)
        ..lineTo(end.dx, end.dy);
      if (i % 20 == 0) {
        final a = v * (r * .879);
        final b = Offset.fromDirection((i + 50) * _tau / 240, r * .879);
        ticks
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy);
        canvas.drawCircle(v * (r * .903), r * .008, dot);
      } else if (i % 20 == 10) {
        star(canvas, v * (r * .904), r * .019, dot);
      }
    }
    canvas.drawPath(ticks, pen);
    canvas.restore();
  }

  static void sky(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final center = bounds.center;
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawColor(DuelTheme.background, BlendMode.srcOver);
    final light = Paint();
    void halo(Alignment a, double radius, Color color) {
      light.shader = RadialGradient(
        colors: [color, color.withAlpha(0)],
        center: a,
        radius: radius,
      ).createShader(bounds);
      canvas.drawRect(bounds, light);
    }

    halo(const Alignment(-.85, -.65), .83, const Color(0xE2195164));
    halo(const Alignment(.95, .5), .82, const Color(0xAF582E42));
    halo(Alignment.center, .59, const Color(0xDA08112A));
    final r = math.max(size.width * .463, size.height * .62);
    final dust = math.Random(171);
    final spark = Paint();
    for (
      int i = 0;
      i < (size.width * size.height / 1480).clamp(160, 1100);
      i++
    ) {
      final p = Offset(
        size.width * dust.nextDouble(),
        size.height * dust.nextDouble(),
      );
      spark.color = (i % 4 == 0 ? DuelTheme.gold : Colors.white).withAlpha(
        30 + dust.nextInt(135),
      );
      if (i % 23 == 0) {
        star(canvas, p, 1 + dust.nextDouble() * 4, spark);
      } else {
        canvas.drawCircle(p, .28 + dust.nextDouble() * .78, spark);
      }
    }
    dial(canvas, center, r, const Color(0x49D5B379));
    final orbit = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65;
    canvas.translate(center.dx, center.dy);
    for (final sign in [-1, 1]) {
      canvas.save();
      canvas.rotate(sign * .43);
      orbit.color = (sign > 0 ? DuelTheme.aqua : DuelTheme.gold).withAlpha(58);
      for (final extra in [0.0, 11.0]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: r * 2.8,
            height: r * 1.06 + extra,
          ),
          orbit,
        );
      }
      for (final t in [0.0, math.pi]) {
        final p = Offset(
          math.cos(t + .61) * r * 1.4,
          math.sin(t + .61) * r * .53,
        );
        star(canvas, p, 8, spark..color = DuelTheme.gold);
        canvas.drawCircle(p, 11, orbit);
      }
      canvas.restore();
    }
    canvas.restore();
  }
}

class SkyPainter extends CustomPainter {
  const SkyPainter();
  @override
  void paint(Canvas canvas, Size size) => CelestialArt.sky(canvas, size);
  @override
  bool shouldRepaint(SkyPainter oldDelegate) => false;
}

/// Faceted dragon crest, drawn with an angular brow and a separate glowing eye.
/// The silhouette faces inward on either side of the matchup.
class DragonCrest extends CustomPainter {
  const DragonCrest(this.color, {this.flip = false});
  final Color color;
  final bool flip;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(flip ? size.width : 0, 0);
    canvas.scale(size.width / 200 * (flip ? -1 : 1), size.height / 200);
    final paint = Paint()..strokeJoin = StrokeJoin.round;
    final dark = Color.lerp(DuelTheme.background, color, .09)!;
    void facet(double f, List<double> coords, {bool edge = false}) {
      final path = Path()..moveTo(coords[0], coords[1]);
      for (int i = 2; i < coords.length; i += 2) {
        path.lineTo(coords[i], coords[i + 1]);
      }
      path.close();
      canvas.drawPath(
        path,
        paint
          ..style = PaintingStyle.fill
          ..color = Color.lerp(dark, color, f)!,
      );
      if (edge) {
        canvas.drawPath(
          path,
          paint
            ..style = PaintingStyle.stroke
            ..color = color.withAlpha(140)
            ..strokeWidth = .8,
        );
      }
    }

    // Long neck and backswept spines.
    facet(.04, [
      3,
      200,
      38,
      151,
      19,
      152,
      55,
      122,
      31,
      110,
      76,
      99,
      59,
      73,
      112,
      93,
      96,
      126,
      115,
      169,
      156,
      200,
    ], edge: true);
    facet(.24, [0, 200, 45, 145, 95, 122, 58, 151]);
    facet(.35, [21, 151, 64, 115, 102, 104, 74, 128]);
    facet(.12, [19, 200, 77, 144, 94, 136, 77, 157, 90, 200]);
    for (int i = 0; i < 4; i++) {
      final x = 90.0 + i * i * 2.2, y = 129.0 + i * 16;
      facet(.19, [
        x,
        y,
        x + 16,
        y - 10,
        x + 27,
        y + 4,
        x + 7,
        y + 15,
      ], edge: true);
      facet(.5, [x, y, x + 16, y - 10, x + 9, y - 2]);
    }
    // Split horns, cheek plates and jaw.
    facet(.14, [99, 86, 37, 14, 75, 37, 121, 74, 137, 84], edge: true);
    facet(.68, [37, 14, 75, 37, 119, 72, 84, 54]);
    facet(.27, [84, 75, 18, 50, 44, 84, 91, 110, 142, 99], edge: true);
    facet(.57, [18, 50, 83, 74, 100, 88, 65, 74]);
    facet(.04, [
      125,
      87,
      91,
      62,
      72,
      26,
      99,
      52,
      122,
      63,
      145,
      87,
      184,
      112,
      178,
      127,
      167,
      132,
      131,
      113,
      143,
      132,
      166,
      143,
      154,
      147,
      116,
      132,
      98,
      111,
      51,
      102,
      93,
      94,
    ], edge: true);
    facet(.55, [72, 26, 99, 52, 122, 63, 146, 89, 115, 68, 94, 58]);
    facet(.18, [75, 34, 100, 66, 117, 73, 132, 92, 92, 65]);
    facet(.38, [75, 83, 109, 82, 151, 99, 108, 94]);
    facet(.30, [147, 96, 184, 112, 176, 117, 142, 111]);
    facet(.70, [134, 87, 180, 109, 148, 99]);
    facet(.48, [111, 96, 55, 102, 91, 118]);
    facet(.28, [92, 118, 57, 130, 112, 98, 125, 101]);
    facet(.40, [109, 114, 145, 142, 164, 144, 133, 130]);
    facet(.78, [165, 125, 174, 127, 167, 139]);
    facet(.66, [153, 120, 159, 122, 156, 129]);
    facet(.82, [176, 112, 184, 112, 181, 118]);
    final eye = Path()
      ..moveTo(115, 89)
      ..lineTo(139, 98)
      ..lineTo(129, 99)
      ..close();
    canvas.drawPath(
      eye,
      Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawPath(eye, Paint()..color = DuelTheme.ivory);
    canvas.restore();
  }

  @override
  bool shouldRepaint(DragonCrest oldDelegate) =>
      color != oldDelegate.color || flip != oldDelegate.flip;
}
