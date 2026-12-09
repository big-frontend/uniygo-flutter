// 场地区域高亮/计数派生 Provider：给场地上的墓效/额外召唤提示与区域浏览
// 器的「隐藏张数」提供响应式值。
//
// 从 duel_field_derived.dart 拆出（activatableZoneKeys / zoneHiddenCount）。
//
// ⚠️ 手写 Provider 必须显式声明 `dependencies:`（列出所有 ref.watch/read 的
// 房间级 provider），否则会解析到根容器而不是房间 scope，详见
// duel_action_menu_provider.dart 文件头的维护约定。

import '../../util/action_resolve.dart';
import 'duel_board_provider.dart';
import 'select_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 当前窗口下，墓地/除外/额外中「有可发动/可召唤卡」的区域 key 集合，
/// 用于场地上的可发动区域高亮提醒（智能打牌反馈：墓效/额外召唤提示）。
///
/// 仅覆盖主阶段 idle 指令窗口：战斗指令窗口（MSG_SELECT_BATTLE_CMD）的
/// action 是攻击，attacker 均在场上，不涉及墓地/除外/额外发动；
/// 战斗中的快速效果走 MSG_SELECT_CHAIN，属另一套交互，不在此处理。
final activatableZoneKeysProvider = Provider<Set<String>>(
  (ref) => _activatableZoneKeys(ref),
  dependencies: [duelBoardProvider, selectProvider],
);

/// 区域浏览器的「隐藏数量」展示值。
final zoneHiddenCountProvider = Provider.family<int, String>(
  (ref, zoneKey) => _zoneHiddenCount(ref, zoneKey),
  dependencies: [duelBoardProvider],
);

Set<String> _activatableZoneKeys(Ref ref) {
  // 只用到 myController，按字段收窄订阅。
  final myController = ref.watch(
    duelBoardProvider.select((s) => s.myController),
  );
  final select = ref.watch(selectProvider);
  if (!select.hasIdleCommand ||
      !select.hasActivePrompt) {
    return const {};
  }
  final result = <String>{};
  for (final action in select.selectedIdleActions) {
    final prefix = locationToZonePrefix(action.location);
    if (prefix == null) continue;
    final owner = action.controller == myController ? 'self' : 'opp';
    result.add('${owner}_$prefix');
  }
  return result;
}

int _zoneHiddenCount(Ref ref, String zoneKey) {
  // 按 zoneKey 的 switch 分支只取六个计数中的一个，但分支键是运行期字面量，
  // 无法在 provider 层预先算出一个 select 表达式；这里保持整块 watch board
  // （DuelBoardState 是不可变 copyWith，未变字段复用同一实例，成本可接受）。
  final board = ref.watch(duelBoardProvider);
  switch (zoneKey) {
    case 'self_grave':
      return board.selfGrave;
    case 'opp_grave':
      return board.oppGrave;
    case 'self_removed':
      return board.selfRemoved;
    case 'opp_removed':
      return board.oppRemoved;
    case 'self_extra':
      return board.selfExtra;
    case 'opp_extra':
      return board.oppExtra;
    default:
      return 0;
  }
}
