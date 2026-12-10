/// 场上卡离场去向的纯函数（可单测）。
///
/// biz 的 [DuelBoardState.cardMoveEvent] **只保留同帧最后一条**移动事件，
/// 所以 Link 召唤这种「两张素材同帧送墓 + 新怪兽落 EMZ」的场景只有一个
/// 事件可用：其余离场的卡拿不到去向，只能退回「原地倒地」，实机看起来
/// 像没送进墓地。这里优先用事件给出精确去向，再用「墓地 / 额外卡组新增
/// 的卡码」把剩下的补齐。
library;

import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_DECK,
        CARD_ZONE_EXTRA,
        CARD_ZONE_FZONE,
        CARD_ZONE_GRAVE,
        CARD_ZONE_SZONE;

import '../components/card/card_state.dart';

/// 计算 prev → next 这一帧里，**从场上消失**的卡各自的离场轨迹。
///
/// 返回「卡槽 key → 去向」；没有去向的卡（回手 / 除外 / 超量素材等设计稿
/// 没有专门轨迹的去处）不出现在结果里，由卡层退回「原地倒地」。
Map<String, CardExit> exitDestinationsOf(
  DuelBoardState prev,
  DuelBoardState next,
) {
  final exits = <String, CardExit>{};

  // 1) 精确去向：同帧最后一条移动事件。
  final event = next.cardMoveEvent;
  if (event != null && next.cardMoveTick != prev.cardMoveTick) {
    final exit = switch (event.toLocation) {
      CARD_ZONE_GRAVE => CardExit.grave,
      CARD_ZONE_DECK => CardExit.deck,
      CARD_ZONE_EXTRA => CardExit.extra,
      _ => null,
    };
    if (exit != null) {
      // 场地魔法（FZONE 0x100）在 fieldCards 里归一化为魔陷区 5 号位，
      // 与 biz 的 _normalizeFieldZone 保持一致，否则 from key 对不上。
      var zone = event.fromLocation;
      var sequence = event.fromSequence;
      if ((zone & CARD_ZONE_FZONE) != 0) {
        zone = CARD_ZONE_SZONE;
        sequence = 5;
      }
      exits['${event.fromController}_${zone}_$sequence'] = exit;
    }
  }

  // 2) 同帧多张同时离场：事件只剩最后一张，其余按目标堆新增的卡码补。
  final gone = <String, FieldCard>{
    for (final entry in prev.fieldCards.entries)
      if (!next.fieldCards.containsKey(entry.key)) entry.key: entry.value,
  };
  if (gone.isEmpty) return exits;

  final graveCodes = <int>{
    ..._newCodes(prev.selfGraveCodes, next.selfGraveCodes),
    ..._newCodes(prev.opponentGraveCodes, next.opponentGraveCodes),
  };
  final extraCodes = <int>{
    ..._newCodes(prev.selfExtraCodes, next.selfExtraCodes),
    ..._newCodes(prev.opponentExtraCodes, next.opponentExtraCodes),
  };
  for (final entry in gone.entries) {
    if (exits.containsKey(entry.key)) continue;
    final code = entry.value.code;
    if (code <= 0) continue;
    if (graveCodes.contains(code)) {
      exits[entry.key] = CardExit.grave;
    } else if (extraCodes.contains(code)) {
      exits[entry.key] = CardExit.extra;
    }
  }
  return exits;
}

/// 多重集合差：after 里比 before 多出来的卡码（同码多张按数量算）。
///
/// 不能用 after.toSet 减 before.toSet：墓地里已经躺着同码的卡时，
/// 再送一张同码下去会被误判成「没新增」。
Set<int> _newCodes(List<int> before, List<int> after) {
  final budget = <int, int>{};
  for (final code in before) {
    if (code > 0) budget[code] = (budget[code] ?? 0) + 1;
  }
  final added = <int>{};
  for (final code in after) {
    if (code <= 0) continue;
    final left = budget[code] ?? 0;
    if (left > 0) {
      budget[code] = left - 1;
    } else {
      added.add(code);
    }
  }
  return added;
}
