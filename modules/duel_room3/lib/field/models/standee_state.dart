/// 立牌（场上卡）的呈现数据模型与快照 diff 结果。
///
/// 场景层不依赖 biz：`FieldCard` → [StandeeCardView] 的映射在
/// `util/field_3d_mapper.dart`，diff 算法在 `util/standee_diff.dart`。
library;

/// 平铺卡牌的登场方式（场景层自有枚举，biz 的 `SummonEffectType`
/// 由桥接层映射）。
enum StandeeEntrance { appear, summon, set, flip }

/// 平铺卡牌的离场去向（设计稿「03 动效时间轴」第 02/04/05 行）。
///
/// 三条演出**都不一样**，不能共用「原地缩没」：
/// - [grave] 送墓：240ms **抛物线**飞向墓地，落地由效果层补清白闪亮
/// - [deck] 回卡组：260ms **逆向收束**回卡组，途中翻到卡背（卡背朝上）
/// - [extra] 回额外：260ms 直飞，途中翻到卡背并收束到 62%
enum StandeeExit { grave, deck, extra }

/// 一张立牌的视图数据（由 biz `FieldCard` 映射而来，场景层不依赖 biz）。
class StandeeCardView {
  const StandeeCardView({
    required this.zoneKey,
    required this.code,
    required this.position,
    this.overlayCount = 0,
  });

  final String zoneKey;
  final int code;
  final int position;
  final int overlayCount;

  bool sameContent(StandeeCardView other) =>
      code == other.code &&
      position == other.position &&
      overlayCount == other.overlayCount;
}

/// 一次快照对比的结果。
class StandeeDiff {
  const StandeeDiff({
    required this.added,
    required this.removed,
    required this.updated,
  });

  /// 新增卡槽（key → 视图）。
  final Map<String, StandeeCardView> added;

  /// 消失的卡槽（key → **消失前**的视图）。
  ///
  /// 要带视图而不是只留 key：离场演出的三条轨迹（送墓抛物线 / 回卡组
  /// 收束 / 回额外变暗）需要沿用立牌原来的卡号与表示形式，光有 key
  /// 拿不到。
  final Map<String, StandeeCardView> removed;

  /// 内容变化的卡槽（key → 新视图）。
  final Map<String, StandeeCardView> updated;

  bool get isEmpty => added.isEmpty && removed.isEmpty && updated.isEmpty;
}
