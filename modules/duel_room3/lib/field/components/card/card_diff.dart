/// 场上卡快照 diff（纯 Dart，可单测）。
///
/// 输入为「卡槽 key → 场上卡」映射的**前后两次快照**，输出增/删/改集合。
/// 卡的身份 = 卡槽 key：跨槽移动表现为 remove+add（显式演出如破坏/送墓
/// 由效果系统按事件另行驱动）。
///
/// 直接用 biz 的 FieldCard，不再另造一层视图模型：它已经带
/// controller/zone/sequence（zoneKey 派生）、position、overlayCount。
library;

import 'package:biz/duel/states/field_card.dart';

import 'card_state.dart';

/// 两张卡在**渲染相关字段**上是否等价（卡号 / 表示形式 / 素材数）。
///
/// 数值（攻守）与禁用态不影响立牌外观，不进比较——否则每次数值刷新都会
/// 触发一次重排动画。
bool sameCardContent(FieldCard a, FieldCard b) =>
    a.code == b.code &&
    a.position == b.position &&
    a.overlayCount == b.overlayCount &&
    _sameCounters(a.counters, b.counters);

bool _sameCounters(Map<int, int> a, Map<int, int> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

CardDiff diffFieldCards(
  Map<String, FieldCard> prev,
  Map<String, FieldCard> next,
) {
  final added = <String, FieldCard>{};
  final updated = <String, FieldCard>{};
  for (final entry in next.entries) {
    final old = prev[entry.key];
    if (old == null) {
      added[entry.key] = entry.value;
    } else if (!sameCardContent(old, entry.value)) {
      updated[entry.key] = entry.value;
    }
  }
  final removed = <String, FieldCard>{
    for (final entry in prev.entries)
      if (!next.containsKey(entry.key)) entry.key: entry.value,
  };
  return CardDiff(added: added, removed: removed, updated: updated);
}
