import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flutter/animation.dart';

/// 卡槽 hover 缩放动效：0.3s easeOutBack 曲线，缩放中心为槽位锚点。
class SlotHoverEffect {
  static const _hoverCurve = Cubic(0.34, 1.56, 0.64, 1);
  static const _hoverScale = 1.12;

  Effect? _scaleFx;

  void apply(PositionComponent target, bool hovering) {
    _scaleFx?.removeFromParent();
    _scaleFx = ScaleEffect.to(
      Vector2.all(hovering ? _hoverScale : 1.0),
      CurvedEffectController(0.3, _hoverCurve),
    );
    target.add(_scaleFx!);
  }
}
