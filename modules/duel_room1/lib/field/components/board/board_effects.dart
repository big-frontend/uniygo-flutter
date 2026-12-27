import 'dart:math';
import 'dart:ui';

import '../../../theme/celestial_art.dart';
import '../../../theme/duel_theme.dart';

/// 视口星空与棋盘辉光、尘埃共用 Flame 时钟。
class BoardEffects {
  static final _random = Random();

  final List<Offset> _dustParticles = List.generate(
    35,
    (_) => Offset(_random.nextDouble(), _random.nextDouble()),
  );

  static final _starPath = CelestialArt.starPath(Offset.zero, 1);
  static final _starRandom = Random(171);
  static final _stars = List.generate(48, (_) {
    return (
      x: _starRandom.nextDouble(),
      y: _starRandom.nextDouble(),
      speed: .6 + _starRandom.nextDouble() * .8,
    );
  });
  final _spark = Paint();
  double _time = 0;

  double get dialAngle => _time * pi / 18 - pi / 4;

  void paintStars(Canvas canvas, Size size) {
    final scale = (size.shortestSide / 720).clamp(.7, 1.5);
    for (var i = 0; i < _stars.length; i++) {
      final star = _stars[i];
      final phase = _time * star.speed + i;
      final light = .5 + .5 * sin(phase);
      final position = Offset(
        star.x * size.width + 8 * scale * cos(phase * .4),
        star.y * size.height + 18 * scale * sin(phase * .3),
      );
      _spark.color = (i.isEven ? DuelTheme.ivory : DuelTheme.aqua).withValues(
        alpha: .12 + .68 * light,
      );
      if (i % 3 == 0) {
        canvas.save();
        canvas.translate(position.dx, position.dy);
        canvas.scale((1 + 4 * light) * scale);
        canvas.drawPath(_starPath, _spark);
        canvas.restore();
      } else {
        canvas.drawCircle(position, (.6 + light) * scale, _spark);
      }
    }
  }

  int get dustCount => _dustParticles.length;

  /// 中央光束呼吸系数（0.6 ~ 1.0）。
  double get pulse => 0.8 + sin(_time * 3.5) * 0.2;

  void update(double dt) {
    _time += dt;
  }

  Offset dustPosition(int index) {
    final p = _dustParticles[index];
    final dx = (p.dx * 1400 - 700) + sin(_time * 0.3 + index) * 30;
    final dy = (p.dy * 1000 - 500) + cos(_time * 0.2 + index) * 30;
    return Offset(dx, dy);
  }
}
