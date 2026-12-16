import 'package:biz/duel/states/duel_lp_state.dart';
import 'package:flame_3d/core.dart';

/// LP toast 当前条目：累计 delta、类型、已播放时长与可选世界锚点。
///
/// delta/age 原地更新：合并窗口内只改数字与计时，对象身份保持稳定，
/// 组件持有的动画令牌/贴图引用不会失效。
class LpToastEntry {
  LpToastEntry({
    required this.player,
    required this.delta,
    required this.kind,
    this.age = Duration.zero,
    this.anchor,
  });

  /// 引擎玩家编号（0/1）。
  final int player;

  /// 合并后的带符号变动值（伤害/支付为负，回复为正；set 为新旧差值）。
  int delta;

  /// 变动类型：决定颜色与中文标签。
  final LpChangeKind kind;

  /// 本条条目已播放时长；合并时清零（即"计时重置"）。
  Duration age;

  /// 本条 toast 的显式世界锚点；为空时使用组件默认锚点。
  Vector3? anchor;

  @override
  String toString() =>
      'LpToastEntry(player:$player delta:$delta kind:$kind '
      'age:${age.inMilliseconds}ms)';
}
