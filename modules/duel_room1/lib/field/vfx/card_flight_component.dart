import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flutter/material.dart';

import '../components/card/card_component.dart';
import '../components/hand_fan/hand_fan_layout.dart';

/// 通用飞卡动画（Flame effects 版）：任意源矩形 → 目标矩形列表，
/// 每张飞行卡一个 [CardComponent]，移动/淡入由 [MoveEffect] +
/// [EffectController.startDelay] 逐张错位驱动，落地回调逐张触发。
///
/// 挂在 camera.viewport（屏幕空间）：卡组→手牌抽卡、场上↔墓地↔手牌等
/// 全区域双向联动飞牌共用。
class CardFlightComponent extends PositionComponent {
  CardFlightComponent({
    required this.codes,
    required this.faceUp,
    required this.source,
    required this.targets,
    required this.onCardArrived,
    required this.onAllDone,
    this.cardSize = const Size(
      HandFanLayout.cardWidth,
      HandFanLayout.cardHeight,
    ),
    this.perCardDuration = perCardSeconds,
    this.stagger = staggerSeconds,
    this.chainFailure,
    this.chainSequence,
    this.destroyed = false,
  }) : super(priority: 100);

  /// 每张卡的飞行时长（抽卡默认值；移动飞牌更快）。
  static const double perCardSeconds = 1.4;

  /// 逐张错位延迟：第 i 张比第 i-1 张晚 staggerSeconds 起飞。
  static const double staggerSeconds = 0.35;

  /// 起飞时的淡入时长（错位等待期间卡片不可见，与原实现一致）。
  static const double _fadeInSeconds = 0.15;

  /// 卡码列表（0 占位 → 渲染卡背）。
  final List<int> codes;

  /// 是否显示卡面（false 渲染卡背）。
  final bool faceUp;

  /// 飞行起点（屏幕矩形）。
  final Rect source;

  /// 每张卡的终点矩形（与 [codes] 一一对应）。
  final List<Rect> targets;

  /// 第 i 张落地回调。
  final void Function(int index) onCardArrived;

  /// 全部落地回调。
  final VoidCallback onAllDone;

  /// 卡体尺寸（抽卡=手牌卡尺寸；场上移动=场地槽位尺寸）。
  final Size cardSize;

  /// 单张飞行时长（秒）。
  final double perCardDuration;

  /// 逐张错位（秒）。
  final double stagger;

  /// 连锁失败 BAN：非空时飞行卡保留 BAN 覆盖层，落地销毁即隐藏。
  final ChainFailure? chainFailure;

  /// 连锁序号：与 BAN 一样在飞行途中显示，落地随组件隐藏。
  final int? chainSequence;

  /// 本次因破坏离场：飞行途中使用裂纹破坏覆盖样式。
  final bool destroyed;

  int _completed = 0;

  @override
  void onLoad() {
    super.onLoad();
    for (var i = 0; i < codes.length; i++) {
      final index = i;
      // 可见卡优先展示卡面：缓存命中会同步换面；未命中时先画卡背兜底，
      // 异步加载完成后切到卡面，不再整段飞行都只看到卡背。
      final card = CardComponent(
        code: codes[i],
        faceDown: !(faceUp && codes[i] > 0),
        width: cardSize.width,
        height: cardSize.height,
        anchor: Anchor.center,
        asyncFaceLoad: faceUp && codes[i] > 0,
      )
        ..position = Vector2(source.center.dx, source.center.dy)
        ..chainFailure = chainFailure
        ..chainDestroyed = destroyed
        ..chainSequence = chainSequence;
      final delay = i * stagger;
      final move = MoveEffect.to(
        Vector2(
          (i < targets.length ? targets[i] : source).center.dx,
          (i < targets.length ? targets[i] : source).center.dy,
        ),
        EffectController(
          duration: perCardDuration,
          curve: Curves.easeOutCubic,
          startDelay: delay,
        ),
      );
      move.onComplete = () {
        onCardArrived(index);
        card.removeFromParent();
        _completed++;
        if (_completed == codes.length) {
          onAllDone();
          removeFromParent();
        }
      };
      card.add(move);
      if (delay > 0) {
        // 错位等待期间不可见，起飞瞬间淡入（对齐旧实现 p<=0 不渲染）。
        card.opacity = 0;
        card.add(
          OpacityEffect.to(
            1.0,
            EffectController(duration: _fadeInSeconds, startDelay: delay),
            target: card,
          ),
        );
      }
      add(card);
    }
  }
}
