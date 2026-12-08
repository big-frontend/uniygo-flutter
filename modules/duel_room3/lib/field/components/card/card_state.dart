/// 场上卡的入场/离场枚举与快照 diff 结果。
///
/// 场上卡直接用 biz 的 FieldCard，不再另造视图模型；本文件只放入场/
/// 离场枚举与快照 diff 结果，diff 算法在 util/card_diff.dart。
library;

import 'package:biz/duel/states/field_card.dart';

/// 平铺卡牌的登场方式（场景层自有枚举，biz 的 `SummonEffectType`
/// 由桥接层映射）。
enum CardEntrance { appear, summon, set, flip }

/// 平铺卡牌的离场去向（设计稿「03 动效时间轴」第 02/04/05 行）。
///
/// 三条演出**都不一样**，不能共用「原地缩没」：
/// - [grave] 送墓：240ms **抛物线**飞向墓地，落地由效果层补清白闪亮
/// - [deck] 回卡组：260ms **逆向收束**回卡组，途中翻到卡背（卡背朝上）
/// - [extra] 回额外：260ms 直飞，途中翻到卡背并收束到 62%
enum CardExit { grave, deck, extra }

/// 一次快照对比的结果。
class CardDiff {
  const CardDiff({
    required this.added,
    required this.removed,
    required this.updated,
  });

  /// 新增卡槽（key → 视图）。
  final Map<String, FieldCard> added;

  /// 消失的卡槽（key → **消失前**的视图）。
  ///
  /// 要带视图而不是只留 key：离场演出的三条轨迹（送墓抛物线 / 回卡组
  /// 收束 / 回额外变暗）需要沿用立牌原来的卡号与表示形式，光有 key
  /// 拿不到。
  final Map<String, FieldCard> removed;

  /// 内容变化的卡槽（key → 新视图）。
  final Map<String, FieldCard> updated;

  bool get isEmpty => added.isEmpty && removed.isEmpty && updated.isEmpty;
}
