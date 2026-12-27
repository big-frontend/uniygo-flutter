// 场地动作解析纯函数：把「当前窗口 + 场地事实」解析成可执行动作与展示标签。
//
// 从 duel_field_derived.dart 的纯函数区整体迁入（原 1–395 行），函数体与
// 注释保持原样，只调整可见性：被另一个库的 provider 文件（duel_action_menu_
// provider / inspector_provider）与页面调用的去掉
// 下划线改 camelCase，纯内部 helper 保持 private。
//
// 两处刻意的例外：
// - _resolveFieldActions（按位置取 idle/battle 动作的 list builder）与同文件的
//   公开入口 resolveFieldActions 同名，会被遮蔽，故保持 private——它只被本
//   文件的入口调用，不需要跨库可见。
// - 需要 Notifier 类型的两段（菜单 onTap 的 dispatch、手牌卡信息查表）随
//   菜单 provider 一起搬到 action_menu_provider.dart：本文件不 import
//   Riverpod，只依赖不可变状态模型，便于单测直接调用。

import 'package:applog/console.dart' as console;

import 'package:duelink/duelink.dart';
import 'package:flutter/foundation.dart';
import 'package:resource_data/card_info.dart' as pkg;

import '../duel/states/duel_board_state.dart';
import '../duel/states/field_card.dart';
import 'field_zone_key.dart';
import '../duel/states/playmat_resolved_action.dart';
import '../duel/states/select/select_prompt.dart';
import '../duel/states/select_state.dart';

// ──────────────────────────────────────────
// 纯函数（不依赖外部服务，只读传入状态）
// ──────────────────────────────────────────

bool isBrowserZone(int location) =>
    location == CARD_ZONE_GRAVE ||
    location == CARD_ZONE_REMOVED ||
    location == CARD_ZONE_EXTRA;

int? controllerForZoneKey(String zoneKey, int myController) {
  if (zoneKey.startsWith('self_')) return myController;
  if (zoneKey.startsWith('opp_')) return 1 - myController;
  return null;
}

int? locationForZoneKey(String zoneKey) {
  if (zoneKey.endsWith('_grave')) return CARD_ZONE_GRAVE;
  if (zoneKey.endsWith('_removed')) return CARD_ZONE_REMOVED;
  if (zoneKey.endsWith('_extra')) return CARD_ZONE_EXTRA;
  return null;
}

String? locationToZonePrefix(int location) {
  if (location == CARD_ZONE_GRAVE) return 'grave';
  if (location == CARD_ZONE_REMOVED) return 'removed';
  if (location == CARD_ZONE_EXTRA) return 'extra';
  return null;
}

// Stringid 只定位描述文本，不能推导卡面效果编号。
String resolvedActionLabel(
  PlaymatResolvedAction action,
  pkg.CardInfo? cardInfo,
) {
  if (action.kind != PlaymatResolvedActionKind.activate) return action.label;
  return cardInfo?.isSpell == true || cardInfo?.isTrap == true ? '发动' : '发动效果';
}

/// 同卡有多个发动动作时优先展示摘要。重复或缺失时仅标出菜单选项顺序。
List<String> resolvedActionLabels(
  List<PlaymatResolvedAction> actions,
  pkg.CardInfo? card,
) {
  final effects = actions
      .where((a) => a.kind == PlaymatResolvedActionKind.activate)
      .toList();
  if (effects.length < 2)
    return [for (final a in actions) resolvedActionLabel(a, card)];
  final summaries = [for (final a in effects) resolvedEffectSummary(a, card)];
  var index = 0;
  return actions.map((a) {
    if (a.kind != PlaymatResolvedActionKind.activate) return a.label;
    final summary = summaries[index++];
    if (summary != null && summaries.where((s) => s == summary).length == 1)
      return summary;
    return '${summary ?? "发动"}（选项$index）';
  }).toList();
}

/// 去掉同一张卡重复下发的等效特殊召唤动作，只保留第一条。
///
/// 引擎（ocgcore）生成 MSG_SELECT_IDLECMD 的特召列表时按「效果」枚举
/// （processor.cpp 的 EFFECT_SPSUMMON_PROC 循环），却用整卡级
/// is_special_summonable 判定：一张卡注册了多个特召手续（如坏兽「到对方场上」/
/// 「到自己场上」）时，只要任意一个手续条件成立，同一张卡会按手续数重复出现在
/// 下发列表里。这些重复条目的 response 只定位到卡、选中后行为完全等价（引擎
/// 在 special_summon_rule 里重新筛真正可用的手续，有多个时会再发 SELECT_OPTION
/// 让玩家选去向），故菜单只保留第一条。
List<PlaymatResolvedAction> deduplicateSpecialSummons(
  List<PlaymatResolvedAction> actions,
) {
  final seen = <String>{};
  final result = <PlaymatResolvedAction>[];
  for (final action in actions) {
    if (action.kind == PlaymatResolvedActionKind.specialSummon) {
      final key =
          '${action.controller}:${action.location}:${action.sequence}:${action.code}';
      if (!seen.add(key)) continue;
    }
    result.add(action);
  }
  return result.length == actions.length ? actions : result;
}

PlaymatResolvedAction _resolveIdleAction(IdleAction action, int myController) {
  return PlaymatResolvedAction(
    label: action.label(myController),
    response: action.sequence,
    effectDescription: action.effectDescription,
    kind: action.kind,
    code: action.code,
    controller: action.controller,
    location: action.location,
    sequence: action.locationSequence,
  );
}

PlaymatResolvedAction _resolveBattleAction(BattleAction action) {
  return PlaymatResolvedAction(
    label: action.label,
    response: action.sequence,
    effectDescription: action.effectDescription,
    kind: action.kind,
    code: action.code,
    controller: action.attackerController,
    location: action.attackerLocation,
    sequence: action.attackerSequence,
  );
}

List<PlaymatResolvedAction> resolveHandActions(
  int sequence,
  SelectState select,
  DuelBoardState board,
) {
  if (!select.hasIdleCommand || !select.hasActivePrompt) {
    return const [];
  }
  return deduplicateSpecialSummons(
    select.selectedIdleActions
        .where(
          (action) =>
              action.controller == board.myController &&
              action.location == CARD_ZONE_HAND &&
              action.locationSequence == sequence,
        )
        .map((action) => _resolveIdleAction(action, board.myController))
        .toList(growable: false),
  );
}

List<PlaymatResolvedAction> _resolveFieldActions(
  int controller,
  int location,
  int sequence,
  int? code,
  SelectState select,
  DuelBoardState board,
) {
  if (!select.hasActivePrompt) {
    return const [];
  }

  final actions = <PlaymatResolvedAction>[];
  if (select.hasIdleCommand) {
    final idleActions = select.selectedIdleActions
        .where(
          (action) =>
              action.controller == controller && action.location == location,
        )
        .toList(growable: false);
    final exactIdleActions = idleActions
        .where((action) => action.locationSequence == sequence)
        .map((action) => _resolveIdleAction(action, board.myController));
    actions.addAll(exactIdleActions);
    if (actions.isEmpty && code != null && code > 0) {
      final codeMatchedActions = idleActions
          .where((action) => action.code == code)
          .map((action) => _resolveIdleAction(action, board.myController))
          .toList(growable: false);
      if (codeMatchedActions.length == 1) {
        actions.addAll(codeMatchedActions);
      }
    }
  }
  if (select.hasBattleCommand) {
    actions.addAll(
      select.selectedBattleActions
          .where(
            (action) =>
                action.attackerController == controller &&
                action.attackerLocation == location &&
                action.attackerSequence == sequence,
          )
          .map(_resolveBattleAction),
    );
  }
  return deduplicateSpecialSummons(actions);
}

List<PlaymatResolvedAction> resolveZoneActions(
  int controller,
  int location,
  int code,
  int? sequence,
  SelectState select,
  DuelBoardState board,
) {
  if (!select.hasActivePrompt || !isBrowserZone(location)) {
    return const [];
  }

  final actions = <PlaymatResolvedAction>[];
  if (select.hasIdleCommand) {
    actions.addAll(
      select.selectedIdleActions
          .where(
            (action) =>
                action.code == code &&
                action.controller == controller &&
                action.location == location &&
                (sequence == null || action.locationSequence == sequence),
          )
          .map((action) => _resolveIdleAction(action, board.myController)),
    );
  }
  if (select.hasBattleCommand) {
    actions.addAll(
      select.selectedBattleActions
          .where(
            (action) =>
                action.type == 0 &&
                action.code == code &&
                action.attackerController == controller &&
                action.attackerLocation == location &&
                (sequence == null || action.attackerSequence == sequence),
          )
          .map(_resolveBattleAction),
    );
  }
  return deduplicateSpecialSummons(actions);
}

List<PlaymatResolvedAction> resolvePhaseActions(
  SelectState select,
  DuelBoardState board,
) {
  if (!select.hasActivePrompt) {
    return const [];
  }

  if (select.hasIdleCommand) {
    return [
      if (select.enableBp)
        const PlaymatResolvedAction(
          label: '进入战斗阶段',
          response: 6,
          kind: PlaymatResolvedActionKind.toBattlePhase,
        ),
      if (select.enableEp)
        const PlaymatResolvedAction(
          label: '结束回合',
          response: 7,
          kind: PlaymatResolvedActionKind.toEndPhase,
        ),
    ];
  }

  if (select.hasBattleCommand) {
    return [
      if (select.enableM2)
        const PlaymatResolvedAction(
          label: '进入主要阶段2',
          response: 2,
          kind: PlaymatResolvedActionKind.toMainPhase2,
        ),
      if (select.enableEp)
        const PlaymatResolvedAction(
          label: '结束回合',
          response: 3,
          kind: PlaymatResolvedActionKind.toEndPhase,
        ),
    ];
  }

  return const [];
}

List<PlaymatResolvedAction> handActionsForSequence(
  int sequence,
  SelectState select,
  DuelBoardState board,
) {
  final actions = resolveHandActions(sequence, select, board);
  // 魔法/陷阱卡：发动在上，盖放在下
  if (actions.length <= 1) return actions;
  final sorted = List<PlaymatResolvedAction>.of(actions);
  sorted.sort((a, b) {
    if (a.kind == PlaymatResolvedActionKind.activate &&
        b.kind == PlaymatResolvedActionKind.spellSet) {
      return -1;
    }
    if (b.kind == PlaymatResolvedActionKind.activate &&
        a.kind == PlaymatResolvedActionKind.spellSet) {
      return 1;
    }
    return 0;
  });
  return sorted;
}

/// 场上卡在当前窗口下可执行的动作（含空匹配时的调试日志）。
/// 供 fieldActionMenuProvider 与页面交互方法（handleFieldCardTap）共用。
List<PlaymatResolvedAction> resolveFieldActions(
  FieldCard fieldCard,
  SelectState select,
  DuelBoardState board,
) {
  final actions = _resolveFieldActions(
    fieldCard.controller,
    fieldCard.zone,
    fieldCard.sequence,
    fieldCard.code,
    select,
    board,
  );
  if (actions.isEmpty && select.hasIdleCommand && select.hasActivePrompt) {
    final candidateDebug = !kDebugMode
        ? ''
        : select.selectedIdleActions
              .map(
                (action) =>
                    '${action.type}:${action.sequence}:code=${action.code}:c=${action.controller}:z=${action.location}:s=${action.locationSequence}',
              )
              .join(', ');
    if (kDebugMode) {
      console.log(
        'fieldActionsForCard: no match for code=${fieldCard.code} c=${fieldCard.controller} z=${fieldCard.zone} s=${fieldCard.sequence}; '
        'idleActions=[$candidateDebug]',
      );
    }
  }
  return actions;
}

/// 通过卡码校验编码，兼容旧核心的低 4 位与 EDO 的低 20 位索引。
int? resolvedEffectIndex(PlaymatResolvedAction action) {
  final desc = action.effectDescription;
  final code = action.code;
  if (desc == null || desc <= 0 || code == null || code <= 0) return null;
  if (desc >> 4 == code) return desc & 0xf;
  if (desc >> 20 == code) return desc & 0xfffff;
  return null;
}

String? resolvedEffectSummary(
  PlaymatResolvedAction action,
  pkg.CardInfo? card,
) {
  if (action.kind != PlaymatResolvedActionKind.activate) return null;
  final index = resolvedEffectIndex(action);
  if (index == null || card == null || index >= card.strings.length)
    return null;
  final text = card.strings[index]?.trim();
  return text == null || text.isEmpty ? null : text;
}
