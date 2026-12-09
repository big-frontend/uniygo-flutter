// 场地动作解析纯函数：把「当前窗口 + 场地事实」解析成可执行动作与展示标签。
//
// 从 duel_field_derived.dart 的纯函数区整体迁入（原 1–395 行），函数体与
// 注释保持原样，只调整可见性：被另一个库的 provider 文件（duel_action_menu_
// provider / multi_card_provider / zone_highlight_provider）与页面调用的去掉
// 下划线改 camelCase，纯内部 helper 保持 private。
//
// 两处刻意的例外：
// - _resolveFieldActions（按位置取 idle/battle 动作的 list builder）与同文件的
//   公开入口 resolveFieldActions 同名，会被遮蔽，故保持 private——它只被本
//   文件的入口调用，不需要跨库可见。
// - 需要 Notifier 类型的两段（菜单 onTap 的 dispatch、手牌卡信息查表）随
//   菜单 provider 一起搬到 duel_action_menu_provider.dart：本文件不 import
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

String resolvedActionLabel(
  PlaymatResolvedAction action,
  pkg.CardInfo? cardInfo,
) {
  final isSpellTrap = cardInfo?.isSpell == true || cardInfo?.isTrap == true;
  switch (action.kind) {
    case PlaymatResolvedActionKind.activate:
      return isSpellTrap ? '发动' : action.label;
    default:
      return action.label;
  }
}

/// 「坏兽」系列的卡组代码（setcode 低 16 位），用于区分往双方场上的特召。
const int _kaijuSetcode = 0xd3;

/// 是否为「坏兽」系列卡（如坏星坏兽 基兹基尔）。
bool isKaiju(pkg.CardInfo? cardInfo) => cardInfo != null &&
    cardInfo.setcode.any((sc) => (sc & 0xffff) == _kaijuSetcode);

/// 当一张卡有多个特殊召唤动作时，为其生成可区分的展示标签。
String disambiguatedSpLabel(int ordinal, bool kaiju) {
  // 坏兽的顺序约定：脚本里「往对方场上特召（解放对方怪兽）」先注册、
  // 「往自己场上特召（对方场上有坏兽时）」后注册，引擎按效果注册顺序下发。
  if (kaiju) {
    if (ordinal == 0) return '特殊召唤（到对方场上）';
    if (ordinal == 1) return '特殊召唤（到自己场上）';
  }
  return '特殊召唤（方式${ordinal + 1}）';
}

/// 为同一张卡的一组动作生成展示标签。
///
/// 引擎（ocgcore）对一张卡注册了多个特召规则时（如坏兽可同时「解放对方怪兽
/// 往对方场上特召」与「对方场上有坏兽时往自己场上特召」），会下发多个同为
/// 「特殊召唤」的选项，且协议里不带特召去向。这里按去向/序号区分，避免菜单里
/// 出现多个一模一样、无法区分的条目。
List<String> disambiguateActionLabels(
  List<PlaymatResolvedAction> actions,
  pkg.CardInfo? cardInfo,
) {
  final labels = actions
      .map((action) => resolvedActionLabel(action, cardInfo))
      .toList();

  final spIndexes = <int>[
    for (var i = 0; i < actions.length; i++)
      if (actions[i].kind == PlaymatResolvedActionKind.specialSummon) i,
  ];
  if (spIndexes.length <= 1) return labels;

  final kaiju = isKaiju(cardInfo);
  for (var k = 0; k < spIndexes.length; k++) {
    labels[spIndexes[k]] = disambiguatedSpLabel(k, kaiju);
  }
  return labels;
}

PlaymatResolvedAction _resolveIdleAction(IdleAction action, int myController) {
  return PlaymatResolvedAction(
    label: action.label(myController),
    response: action.sequence,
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
  if (!select.hasIdleCommand ||
      !select.hasActivePrompt) {
    return const [];
  }
  return select.selectedIdleActions
      .where(
        (action) =>
            action.controller == board.myController &&
            action.location == CARD_ZONE_HAND &&
            action.locationSequence == sequence,
      )
      .map((action) => _resolveIdleAction(action, board.myController))
      .toList(growable: false);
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
  return actions;
}

List<PlaymatResolvedAction> resolveZoneActions(
  int controller,
  int location,
  int code,
  int? sequence,
  SelectState select,
  DuelBoardState board,
) {
  if (!select.hasActivePrompt ||
      !isBrowserZone(location)) {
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
  return actions;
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
  if (actions.isEmpty &&
      select.hasIdleCommand &&
      select.hasActivePrompt) {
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

// ──────────────────────────────────────────
// 就地选择可行性 / 题面候选项 / 选卡卡密回查
//
// 从 select_provider.dart 文件尾部迁入：这四项都不依赖 Notifier，只读传入的
// 题面与战场快照，故与其它场地解析纯函数同层（select_provider 改为 import
// 本文件使用，单测可直接调用）。
// ──────────────────────────────────────────

/// 就地选择可用性（纯函数版）：选项全部落在可直接点击的区域
/// （己方手牌 / 双方场上实际存在的卡）。
bool resolveInlineSelectActive(SelectPrompt? select, DuelBoardState board) {
  if (select == null || !select.supportsInlineSelect) return false;
  final options = optionsOf(select);
  if (options.isEmpty) return false;
  return options.every((option) => _isInlineVisibleOptionIn(option, board));
}

/// 选择题面的候选项（Phase B：过渡 getter 删除后改由模式匹配取变体字段；
/// 不带候选项的变体为空表，与原基类中性默认值一致）。
List<SelectOption> optionsOf(SelectPrompt? select) => switch (select) {
  CardPrompt(:final options) ||
  ChainPrompt(:final options) ||
  OptionPrompt(:final options) ||
  AnnounceNumberPrompt(:final options) ||
  AnnounceAttribPrompt(:final options) ||
  AnnounceRacePrompt(:final options) ||
  PositionPrompt(:final options) ||
  EffectYnPrompt(:final options) ||
  PlacePrompt(:final options) ||
  TributePrompt(:final options) ||
  UnselectPrompt(:final options) ||
  SumPrompt(:final options) ||
  CounterPrompt(:final options) ||
  SortPrompt(:final options) => options,
  _ => const <SelectOption>[],
};

/// 选卡选项卡密回查：服务端 MSG_SELECT_CARD 载荷对候选卡可能下发 code=0，
/// 客户端需按位置回查本地已同步的公开区域卡密（墓地/除外/额外）。
///
/// - code>0 直接返回原值；
/// - 卡组/手牌（[DuelBoardState.zoneCodeListFor] 返回 null）保持 0：卡背占位；
/// - 场上卡不在此回查（由内联点选承载）。
int resolveSelectOptionCode(
  int code,
  int controller,
  int zone,
  int sequence,
  DuelBoardState board,
) {
  if (code > 0) return code;
  final list = board.zoneCodeListFor(controller, zone);
  if (list == null || sequence < 0 || sequence >= list.length) return code;
  final resolved = list[sequence];
  return resolved > 0 ? resolved : code;
}

bool _isInlineVisibleOptionIn(SelectOption option, DuelBoardState board) {
  if (option.zone == CARD_ZONE_HAND) {
    return option.controller == board.myController;
  }
  if (option.zone == CARD_ZONE_MZONE || option.zone == CARD_ZONE_SZONE) {
    return board.fieldCards.containsKey(
      zoneKeyOf(option.controller, option.zone, option.sequence),
    );
  }
  // 卡组、墓地、额外、除外等区域不可直接点击，应通过弹窗选择
  return false;
}
