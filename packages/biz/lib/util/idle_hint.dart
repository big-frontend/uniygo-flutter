/// 主阶段空闲窗口的常驻提示文案（「现在能做什么」）。
///
/// 3D 场地在 idle 窗口里既没有模态题面、也没有横幅：玩家结算完一张卡后画面
/// 什么都不提示，很容易以为客户端卡住或点击无效（room1 的 2D 场地有完整的
/// 操作提示条）。这里把当前可执行动作汇成一句话，给 UI 常驻展示。
library;

import 'package:duelink/duelink.dart' show IdleCmdType;

import '../duel/states/select/select_prompt.dart';
import '../duel/states/select_state.dart';

/// idle 窗口可执行动作计数（非 idle 窗口返回 null）。
typedef IdleActionCounts = ({
  int summon,
  int spSummon,
  int set,
  int activate,
  int posChange,
  bool enableBp,
  bool enableEp,
});

IdleActionCounts? idleActionCounts(SelectState select) {
  if (select.currentSelect is! IdleCmdPrompt) return null;
  var summon = 0;
  var spSummon = 0;
  var set = 0;
  var activate = 0;
  var posChange = 0;
  for (final action in select.selectedIdleActions) {
    switch (action.type) {
      case IdleCmdType.summon:
        summon++;
      case IdleCmdType.spSummon:
        spSummon++;
      case IdleCmdType.mset:
        set++;
      case IdleCmdType.sset:
        set++;
      case IdleCmdType.activate:
        activate++;
      case IdleCmdType.posChange:
        posChange++;
      case IdleCmdType.unknown:
        break;
    }
  }
  return (
    summon: summon,
    spSummon: spSummon,
    set: set,
    activate: activate,
    posChange: posChange,
    enableBp: select.enableBp,
    enableEp: select.enableEp,
  );
}

/// 常驻提示文案；idle 窗口以外返回 null。
String? idleActionHint(SelectState select) {
  final counts = idleActionCounts(select);
  if (counts == null) return null;
  final parts = <String>[
    if (counts.summon > 0) '召唤 ${counts.summon}',
    if (counts.spSummon > 0) '特殊召唤 ${counts.spSummon}',
    if (counts.set > 0) '盖放 ${counts.set}',
    if (counts.activate > 0) '发动 ${counts.activate}',
    if (counts.posChange > 0) '改变表示 ${counts.posChange}',
  ];
  if (parts.isEmpty) {
    return counts.enableBp
        ? '主要阶段 · 没有可执行的卡片操作（可进入战斗阶段 / 结束回合）'
        : '主要阶段 · 没有可执行的卡片操作（可结束回合）';
  }
  return '主要阶段 · ${parts.join(' · ')} —— 点击卡片或阶段按钮操作';
}
