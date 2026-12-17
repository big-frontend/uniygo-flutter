import 'dart:math';
import 'dart:ui';

/// 棋盘背景动效：中央辉光呼吸脉动与 35 个漂浮环境尘埃。
class BoardEffects {
  static final _random = Random();

  final List<Offset> _dustParticles = List.generate(
    35,
    (_) => Offset(_random.nextDouble(), _random.nextDouble()),
  );

  double _time = 0;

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
