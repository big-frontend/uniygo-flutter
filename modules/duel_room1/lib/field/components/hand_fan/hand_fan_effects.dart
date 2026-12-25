import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flutter/animation.dart';

import '../card/card_component.dart';
import 'hand_fan_card.dart';
import 'hand_fan_layout.dart';

/// 手牌扇形自身补间动效：选中/hover 上浮放大与洗牌横向偏移。
class HandFanEffects {
  static final _bounceCurve = const Cubic(0.34, 1.56, 0.64, 1);

  Effect? _shuffleFx;
  List<double> _shuffleOffsets = const [];

  /// 上浮/放大动效：从当前值起播，中途反向不跳变。
  ///
  /// [scale] 为手牌局部缩放，上浮像素量随卡体同比例换算。
  void animateState(
    HandFanCard entry,
    void Function() syncPosition, {
    double scale = 1.0,
  }) {
    entry.liftFx?.removeFromParent();
    entry.scaleFx?.removeFromParent();
    final s = scale.isFinite && scale > 0 ? scale : 1.0;
    final active = entry.selected || entry.hovered;
    final targetLift = active
        ? HandFanLayout.activeLift * s
        : entry.highlighted
        ? HandFanLayout.highlightLift * s
        : 0.0;
    final targetScale = active ? HandFanLayout.activeScale : 1.0;
    final startLift = entry.lift;
    entry.liftFx = FunctionEffect<CardComponent>((_, progress) {
      entry.lift = startLift + (targetLift - startLift) * progress;
      syncPosition();
    }, CurvedEffectController(0.25, _bounceCurve));
    entry.scaleFx = ScaleEffect.to(
      Vector2.all(targetScale),
      CurvedEffectController(0.25, _bounceCurve),
    );
    entry.card.addAll([entry.liftFx!, entry.scaleFx!]);
  }

  /// 洗牌动效：每卡随机横向偏移（约 ±1.5 卡位）往返一次，500ms。
  void startShuffle(
    List<HandFanCard> cards, {
    required PositionComponent parent,
    required void Function(HandFanCard entry) syncPosition,
    double scale = 1.0,
  }) {
    if (cards.length < 2) return;
    final s = scale.isFinite && scale > 0 ? scale : 1.0;
    final rnd = math.Random();
    _shuffleOffsets = List.generate(
      cards.length,
      (_) => (rnd.nextDouble() * 2 - 1) * 108.0 * s,
    );
    _shuffleFx?.removeFromParent();
    _shuffleFx = FunctionEffect<PositionComponent>((target, progress) {
      // 0 → 1 → 0：先换位再回位。
      final s = math.sin(progress * math.pi);
      for (var i = 0; i < cards.length; i++) {
        cards[i].shuffleDx = i < _shuffleOffsets.length
            ? _shuffleOffsets[i] * s
            : 0.0;
        syncPosition(cards[i]);
      }
    }, CurvedEffectController(0.5, Curves.linear));
    parent.add(_shuffleFx!);
  }
}
