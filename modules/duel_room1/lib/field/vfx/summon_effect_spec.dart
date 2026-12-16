import 'dart:ui' as ui;

import 'package:biz/duel/states/duel_board_state.dart';
import 'package:cardlive/cardlive.dart';
import 'package:flame/components.dart';

/// biz 特效类型 → cardlive 权威类别（决斗域语义到表现层分类的映射）。
SummonCategory summonCategoryOfEffect(SummonEffectType type) {
  return switch (type) {
    SummonEffectType.normal => SummonCategory.normal,
    SummonEffectType.special => SummonCategory.special,
    SummonEffectType.flip => SummonCategory.flip,
    SummonEffectType.set => SummonCategory.set,
    SummonEffectType.ritual => SummonCategory.ritual,
    SummonEffectType.fusion => SummonCategory.fusion,
    SummonEffectType.synchro => SummonCategory.synchro,
    SummonEffectType.xyz => SummonCategory.xyz,
    SummonEffectType.link => SummonCategory.link,
  };
}

/// 纯映射：biz 事件 + 已解析的位置/卡图 → cardlive 播放请求。
///
/// 卡图克隆由本函数持有，播放结束经 onFinished 释放；是否缓存命中、
/// 何时加载由回放层决定，组件不再反向读取游戏实例。
SummonAnimationSpec summonSpecForEvent(
  SummonEffectEvent event, {
  required Vector2 position,
  ui.Image? cachedImage,
}) {
  final image = cachedImage?.clone();
  return SummonAnimationSpec(
    category: summonCategoryOfEffect(event.type),
    position: position,
    cardImage: image,
    onFinished: image == null ? null : () => image.dispose(),
  );
}
