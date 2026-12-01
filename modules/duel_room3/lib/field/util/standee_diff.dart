/// 立牌快照 diff（纯 Dart，可单测）。
///
/// 输入为「卡槽 key → 卡视图」映射的**前后两次快照**，输出增/删/改集合。
/// 立牌身份 = 卡槽 key：跨槽移动表现为 remove+add（显式演出如破坏/送墓
/// 由效果系统按事件另行驱动）。
library;

import '../models/standee_state.dart';

StandeeDiff diffStandeeCards(
  Map<String, StandeeCardView> prev,
  Map<String, StandeeCardView> next,
) {
  final added = <String, StandeeCardView>{};
  final updated = <String, StandeeCardView>{};
  for (final entry in next.entries) {
    final old = prev[entry.key];
    if (old == null) {
      added[entry.key] = entry.value;
    } else if (!old.sameContent(entry.value)) {
      updated[entry.key] = entry.value;
    }
  }
  final removed = <String, StandeeCardView>{
    for (final entry in prev.entries)
      if (!next.containsKey(entry.key)) entry.key: entry.value,
  };
  return StandeeDiff(added: added, removed: removed, updated: updated);
}
