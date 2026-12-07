/// 轻量 3D 补间引擎（纯 Dart，可单测）。
///
/// 为什么不用 Flame 的 effects：Flame 的 MoveEffect / ScaleEffect /
/// RotateEffect 全部挂在 EffectTarget<PositionProvider|ScaleProvider|
/// ...> 上，这些 mixin 是 2D 的 PositionComponent 才有的；我们的目标
/// 是 flame_3d 的 Component3D（Vector3 position / Quaternion rotation /
/// Vector3 scale），一个都套不上。flame_3d 本身也没有补间层。
///
/// 这里只补两件它没有的东西：
/// - Vector3 的插值（+ 可选中途抛物线弧，抽牌/送墓飞行用）；
/// - 一个共享的 tick 列表：几十个瞬时特效（飞牌、离场轨迹、光束伸缩、
///   伤害数字）共用一次遍历，不必各自往 3D 组件树里挂 Effect 组件。
///
/// 缓动函数不再手写——直接用 Flutter 的 Curves（Flame 本身就依赖它），
/// 名字保持不变，调用方无感。
library;

import 'package:flutter/animation.dart' show Curves;
import 'package:vector_math/vector_math.dart';

typedef EaseFn = double Function(double t);

/// 缓动函数（薄包装：默认参数必须是编译期常量，所以用顶层函数而不是
/// 直接引用 Curves 的实例方法）。
double easeLinear(double t) => Curves.linear.transform(t);
double easeInCubic(double t) => Curves.easeInCubic.transform(t);
double easeInOutCubic(double t) => Curves.easeInOutCubic.transform(t);
double easeOutCubic(double t) => Curves.easeOutCubic.transform(t);
double easeOutBack(double t) => Curves.easeOutBack.transform(t);

/// 单个补间：Vector3 从 [from] 到 [to]。
class Vector3Tween {
  Vector3Tween({
    required this.from,
    required this.to,
    required this.duration,
    required this.apply,
    this.ease = easeInOutCubic,
    this.onComplete,
    this.arcHeight = 0,
  });

  final Vector3 from;
  final Vector3 to;
  final double duration;

  /// 每帧应用插值结果。
  final void Function(Vector3 value) apply;
  final EaseFn ease;
  final void Function()? onComplete;

  /// >0 时在中途附加向上的抛物线弧（抽牌/送墓飞行用）。
  final double arcHeight;

  double elapsed = 0;

  /// 推进 [dt]；返回是否已完成。
  bool tick(double dt) {
    elapsed += dt;
    final raw = duration <= 0 ? 1.0 : (elapsed / duration).clamp(0.0, 1.0);
    final k = ease(raw);
    final value = from + (to - from) * k;
    if (arcHeight > 0) {
      value.y += 4 * arcHeight * raw * (1 - raw);
    }
    apply(value);
    if (raw >= 1) {
      onComplete?.call();
      return true;
    }
    return false;
  }
}

/// 标量补间（透明度/缩放系数等）。
class ScalarTween {
  ScalarTween({
    required this.from,
    required this.to,
    required this.duration,
    required this.apply,
    this.ease = easeInOutCubic,
    this.onComplete,
  });

  final double from;
  final double to;
  final double duration;
  final void Function(double value) apply;
  final EaseFn ease;
  final void Function()? onComplete;

  double elapsed = 0;

  bool tick(double dt) {
    elapsed += dt;
    final raw = duration <= 0 ? 1.0 : (elapsed / duration).clamp(0.0, 1.0);
    apply(from + (to - from) * ease(raw));
    if (raw >= 1) {
      onComplete?.call();
      return true;
    }
    return false;
  }
}

/// 补间调度器：场景组件每帧 [tick]。
class TweenEngine3D {
  final List<Vector3Tween> _vectorTweens = [];
  final List<ScalarTween> _scalarTweens = [];

  void addVector(Vector3Tween tween) => _vectorTweens.add(tween);
  void addScalar(ScalarTween tween) => _scalarTweens.add(tween);

  bool get isIdle => _vectorTweens.isEmpty && _scalarTweens.isEmpty;

  void tick(double dt) {
    // 双列表皆空时直接返回，避免每帧两份 List.of() 空快照分配。
    if (isIdle) return;
    // onComplete 回调可能新增补间（如攻击前扑的返回段），先推进快照、
    // 再统一移除已完成的，避免遍历中修改列表。
    for (final tween in List<Vector3Tween>.of(_vectorTweens)) {
      if (tween.tick(dt)) _vectorTweens.remove(tween);
    }
    for (final tween in List<ScalarTween>.of(_scalarTweens)) {
      if (tween.tick(dt)) _scalarTweens.remove(tween);
    }
  }

  void clear() {
    _vectorTweens.clear();
    _scalarTweens.clear();
  }
}
