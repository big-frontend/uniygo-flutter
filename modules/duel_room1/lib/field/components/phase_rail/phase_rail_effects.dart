import 'dart:math';
import 'dart:ui';

/// 阶段轨道呼吸辉光动效：按时间推进 getter 采样，不持有其他组件状态。
class PhaseRailEffects {
  final Paint glowPaint = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

  double _time = 0;

  void update(double dt) {
    _time += dt;
  }

  /// 可点击阶段按钮/投降按钮的呼吸脉动透明度。
  double get pulse => 0.30 + 0.20 * sin(_time * 3.2);
}
