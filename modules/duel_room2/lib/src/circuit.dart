import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'cards.dart';
import 'kit.dart';
import 'scenario.dart';
import 'track/viewport.dart';

/// Only the painter is invalidated on a racing tick. The track and the HUD
/// stay in separate layers, and a paused route needs no frame callback.
class Circuit extends StatefulWidget {
  const Circuit({
    super.key,
    required this.speed,
    required this.summon,
    required this.dragon,
    required this.knight,
    required this.motion,
  });
  final int speed;
  final RideCard? summon;
  final bool dragon;
  final bool knight;
  final bool motion;

  @override
  State<Circuit> createState() => _CircuitState();
}

class _CircuitState extends State<Circuit> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this);

  void _sync() {
    if (widget.motion) {
      _clock.repeat(period: Duration(milliseconds: 320000 ~/ widget.speed));
    } else {
      _clock.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(Circuit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motion != widget.motion || oldWidget.speed != widget.speed) {
      _sync();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        return Stack(
          fit: StackFit.expand,
          children: [
            TrackViewport(
              speed: widget.speed,
              dragon: widget.dragon,
              knight: widget.knight,
              motion: widget.motion,
            ),
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x99030c21),
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xf302091b),
                    ],
                    stops: [0, .23, .60, 1],
                  ),
                ),
              ),
            ),

            IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _RoadLights(_clock, horizon: .31)),
              ),
            ),
            if (widget.summon case final monster?) ...[
              const ColoredBox(color: Color(0x4900192f)),
              if (monster == RideCard.dragon)
                RepaintBoundary(
                  child: CustomPaint(painter: _SynchroRings(_clock)),
                ),
              Positioned(
                top: h * .13,
                left: w * (monster == RideCard.dragon ? .47 : .26),
                width: w * .48,
                height: h * .64,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: widget.motion ? .1 : 1, end: 1),
                  duration: const Duration(milliseconds: 460),
                  curve: Curves.easeOutCubic,
                  child: SummonArt(monster),
                  builder: (context, opacity, child) =>
                      Opacity(opacity: opacity, child: child),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _RoadLights extends CustomPainter {
  _RoadLights(this.time, {required this.horizon}) : super(repaint: time);
  final Animation<double> time;
  final double horizon;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width * .50, size.height * horizon);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (int i = 0; i < 58; i++) {
      final t = (time.value * 2 + i * .618) % 1;
      final scale = .10 + t * t;
      final side = i.isEven ? -1.0 : 1.0;
      final ray = Offset(
        size.width * .76 * side,
        size.height * (.08 + (i % 13) * .048),
      );
      final end = origin + ray * scale;
      final start = end - ray * (.003 + scale * .093);
      paint
        ..strokeWidth = .5 + scale * 2.4
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            (i % 3 == 0 ? amber : ice).withValues(alpha: .68 * t),
          ],
          begin: side < 0 ? Alignment.centerRight : Alignment.centerLeft,
          end: side < 0 ? Alignment.centerLeft : Alignment.centerRight,
        ).createShader(Rect.fromPoints(start, end));
      canvas.drawLine(start, end, paint);
    }
  }

  @override
  bool shouldRepaint(_RoadLights oldDelegate) => oldDelegate.horizon != horizon;
}

class _SynchroRings extends CustomPainter {
  _SynchroRings(this.time) : super(repaint: time);
  final Animation<double> time;
  static const mint = Color(0xff50ffd3);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value * math.pi * 2;
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas.save();
    canvas.translate(size.width * .38, size.height * .36);
    canvas.rotate(.26);
    canvas.scale(.69, 1.0);
    for (int i = 0; i < 3; i++) {
      final c = Offset(-size.width * .115 * i, size.height * .078 * i);
      final radius = size.height * (.094 + i * .032);
      paint
        ..color = mint
        ..strokeWidth = 18
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
      canvas.drawCircle(c, radius, paint);
      paint
        ..color = white
        ..strokeWidth = 3
        ..maskFilter = null;
      canvas.drawCircle(c, radius, paint);
      paint
        ..color = mint
        ..strokeWidth = 2;
      canvas.drawCircle(c, radius + 7, paint);
      final angle = t * (i == 1 ? -1 : 1) + i;
      for (int j = 0; j < 28; j++) {
        final a = angle + j * math.pi / 14;
        paint.strokeWidth = j % 4 == 0 ? 5 : 1;
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: radius + 13),
          a,
          .14,
          false,
          paint,
        );
      }
      for (int j = 0; j < 4; j++) {
        final p = c + Offset.fromDirection(angle + j * math.pi / 2, radius);
        paint
          ..color = white
          ..strokeWidth = 2;
        canvas.drawCircle(p, 4, paint);
        canvas.drawLine(
          p - const Offset(0, 20),
          p + const Offset(0, 20),
          paint,
        );
        canvas.drawLine(
          p - const Offset(32, 0),
          p + const Offset(32, 0),
          paint,
        );
      }
    }
    canvas.restore();
    paint
      ..color = mint
      ..style = PaintingStyle.fill;
    for (int i = 0; i < 100; i++) {
      final o = Offset(
        size.width * ((i * .618) % 1),
        size.height * ((i * .3123 - time.value) % 1),
      );
      canvas.drawCircle(o, 1.5 + math.sin(t + i), paint);
    }
  }

  @override
  bool shouldRepaint(_SynchroRings oldDelegate) => false;
}
