// 菜单层：打开状态 + 菜单条目派生。
//
// 「菜单」= 阶段菜单 / 手牌菜单 / 场上菜单 / 区域浏览器卡片菜单。
// 三者共用一套语义：同一时刻最多开一个，条目由「当前选择窗口 + 选中卡」
// 派生，点条目 = 回包并清掉选中态。
//
// 为什么状态与派生放在同一个文件：
// 1. 依赖方向单向且短：actionMenuProvider（状态） ← 条目派生 ← 页面；
// 2. 菜单的「开合」与「能点哪些」总是一起改（新增一种题面就要同时加
//    状态变体与条目派生），分开两个文件会让 review 必须来回跳。
// 注意：本文件的 notifier 不得 watch 下面的派生 provider（会成环）。

import 'package:applog/console.dart' as console;

import 'package:flutter/foundation.dart';
import 'package:resource_data/card_info.dart' as pkg;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../states/duel_board_state.dart';
import '../states/duel_menu.dart';
import '../states/action_menu_state.dart';
import '../states/playmat_resolved_action.dart';
import '../states/field_card.dart';
import '../states/select_state.dart' show SelectPromptMode;
import '../../util/action_resolve.dart';
import 'duel_board_provider.dart';
import 'duel_card_info_provider.dart';
import 'inspector_provider.dart';
import 'select_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'action_menu_provider.g.dart';

// ──────────────────────────────────────────
// 状态：当前打开的是哪个菜单
// ──────────────────────────────────────────

/// 菜单开合的唯一真相。
///
/// 只写「开着哪个 + 锚在哪」；条目由本文件下半部分的派生 provider 计算。
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope override
/// 隔离。
@Riverpod(keepAlive: true)
class ActionMenuNotifier extends _$ActionMenuNotifier {
  @override
  OpenMenu? build() => null;

  void openPhase() => state = const PhaseMenu();

  void openHand(int sequence) => state = HandMenu(sequence);

  void openField(FieldCard card) => state = FieldMenu(card);

  void close() {
    if (state == null) return;
    state = null;
  }

  /// 阶段灯点击：已开则收起（开关式）。
  void togglePhase() {
    if (state is PhaseMenu) {
      close();
      return;
    }
    openPhase();
  }

  /// 「回包并清选中态」：先清选中态再回包，避免回包触发的重建读到过期锚点。
  ///
  /// [respond] 返回是否成功（选择窗口已过期时返回 false）；无论成功与否
  /// 菜单都要关掉，否则陈旧菜单会挡住下一次作答。
  void respondAndClose(bool Function() respond) {
    state = null;
    respond();
  }
}

// ──────────────────────────────────────────
// 便捷选择器（页面按需 watch，避免各自写模式匹配）
// ──────────────────────────────────────────

/// 阶段菜单是否打开。
final phaseMenuOpenProvider = Provider<bool>(
  (ref) => ref.watch(actionMenuProvider) is PhaseMenu,
  dependencies: [actionMenuProvider],
);

/// 当前选中的手牌下标（手牌菜单的锚点）。
final selectedHandSequenceProvider = Provider<int?>((ref) {
  final menu = ref.watch(actionMenuProvider);
  return menu is HandMenu ? menu.sequence : null;
}, dependencies: [actionMenuProvider]);

/// 当前选中的场上卡（场上菜单的锚点）。
final selectedFieldCardProvider = Provider<FieldCard?>((ref) {
  final menu = ref.watch(actionMenuProvider);
  return menu is FieldMenu ? menu.card : null;
}, dependencies: [actionMenuProvider]);

/// 是否有任何本地弹层处于打开/选中状态（用于点击穿透抑制）。
final anyOverlayOpenProvider = Provider<bool>(
  (ref) =>
      ref.watch(actionMenuProvider) != null ||
      ref.watch(inspectorProvider).hasOpenPanel,
  dependencies: [actionMenuProvider, inspectorProvider],
);

// ──────────────────────────────────────────
// 派生 Provider（手写 + 显式 dependencies）
// ──────────────────────────────────────────

/// 当前窗口的阶段动作（进入战斗/结束回合/进 M2）。
final phaseActionsProvider = Provider<List<PlaymatResolvedAction>>(
  (ref) => _phaseActions(ref),
  dependencies: [duelBoardProvider, selectProvider],
);

/// 手牌选中卡的操作菜单条目。
final handActionMenuProvider = Provider<List<ActionMenuEntry>>(
  (ref) => _handActionMenu(ref),
  dependencies: [
    duelBoardProvider,
    selectProvider,
    actionMenuProvider,
    duelCardInfoProvider,
    inspectorProvider,
  ],
);

/// 阶段菜单条目（阶段灯点击后的弹层内容）。
final phaseActionMenuProvider = Provider<List<ActionMenuEntry>>(
  (ref) => _phaseActionMenu(ref),
  dependencies: [phaseActionsProvider, selectProvider, actionMenuProvider],
);

/// 场上选中卡的操作菜单条目。
final fieldActionMenuProvider = Provider<List<ActionMenuEntry>>(
  (ref) => _fieldActionMenu(ref),
  dependencies: [
    duelBoardProvider,
    selectProvider,
    actionMenuProvider,
    duelCardInfoProvider,
  ],
);

// ──────────────────────────────────────────
// 实现
// ──────────────────────────────────────────

/// 菜单条目 onTap 的共享「已解析动作 → 回包并清选中态」逻辑。
///
/// 场上菜单与区域浏览器菜单（inspector_provider.dart）共用。
void dispatchResolvedAction(
  PlaymatResolvedAction action, {
  required SelectNotifier selectN,
  required ActionMenuNotifier menuN,
}) {
  if (kDebugMode) {
    console.log('dispatchResolvedAction: ${action.kind} ${action.label}');
  }
  menuN.close();
  selectN.respondCurrentCommand(action.response);
}

/// 手牌 sequence 对应的卡信息（越界或缺卡返回 null）。
pkg.CardInfo? _cardInfoForHandSequence(
  int sequence,
  DuelBoardState board,
  DuelCardInfoNotifier cardInfoN,
) {
  if (sequence < 0 || sequence >= board.selfHand.length) {
    return null;
  }
  return cardInfoN.getCardInfo(board.selfHand[sequence]);
}

/// 当前窗口的阶段动作（进入战斗/结束回合/进 M2）。
List<PlaymatResolvedAction> _phaseActions(Ref ref) {
  ref.watch(duelBoardProvider.select((s) => s.myController));
  final board = ref.read(duelBoardProvider);
  final select = ref.watch(selectProvider);
  return resolvePhaseActions(select, board);
}

List<ActionMenuEntry> _handActionMenu(Ref ref) {
  final board = ref.watch(duelBoardProvider);
  final select = ref.watch(selectProvider);
  final menu = ref.watch(actionMenuProvider);
  ref.watch(duelCardInfoProvider.select((s) => s.version));
  final cardInfoN = ref.read(duelCardInfoProvider.notifier);
  final selectN = ref.read(selectProvider.notifier);
  final menuN = ref.read(actionMenuProvider.notifier);

  final selectedSequence = menu is HandMenu ? menu.sequence : null;
  if (selectedSequence == null ||
      selectedSequence < 0 ||
      selectedSequence >= board.selfHand.length) {
    return const [];
  }
  final cardInfo = _cardInfoForHandSequence(selectedSequence, board, cardInfoN);
  final actions = handActionsForSequence(selectedSequence, select, board);
  final labels = resolvedActionLabels(actions, cardInfo);
  return [
    for (var i = 0; i < actions.length; i++)
      ActionMenuEntry(
        label: labels[i],
        summary: resolvedEffectSummary(actions[i], cardInfo),
        // 与场上菜单共用 dispatchResolvedAction：回包路径统一（含调试日志），
        // 排查「点了手牌没反应」时能看到到底发出去了什么。
        onTap: () =>
            dispatchResolvedAction(actions[i], selectN: selectN, menuN: menuN),
      ),
  ];
}

List<ActionMenuEntry> _phaseActionMenu(Ref ref) {
  final selectN = ref.read(selectProvider.notifier);
  final menuN = ref.read(actionMenuProvider.notifier);
  return ref
      .watch(phaseActionsProvider)
      .map(
        (action) => ActionMenuEntry(
          label: action.label,
          onTap: () {
            menuN.close();
            selectN.respondCurrentCommand(action.response);
          },
        ),
      )
      .toList(growable: false);
}

List<ActionMenuEntry> _fieldActionMenu(Ref ref) {
  ref.watch(duelBoardProvider.select((s) => s.myController));
  final board = ref.read(duelBoardProvider);
  final select = ref.watch(selectProvider);
  final menu = ref.watch(actionMenuProvider);
  ref.watch(duelCardInfoProvider.select((s) => s.version));
  final cardInfoN = ref.read(duelCardInfoProvider.notifier);
  final selectN = ref.read(selectProvider.notifier);

  final menuN = ref.read(actionMenuProvider.notifier);

  final fieldCard = menu is FieldMenu ? menu.card : null;
  if (fieldCard == null) {
    return const [];
  }
  final cardInfo = cardInfoN.getCardInfo(fieldCard.code);
  final actions = resolveFieldActions(fieldCard, select, board);
  final labels = resolvedActionLabels(actions, cardInfo);
  return [
    for (var i = 0; i < actions.length; i++)
      ActionMenuEntry(
        label: labels[i],
        summary: resolvedEffectSummary(actions[i], cardInfo),
        onTap: () =>
            dispatchResolvedAction(actions[i], selectN: selectN, menuN: menuN),
      ),
  ];
}

// ──────────────────────────────────────────
// 让位判定
// ──────────────────────────────────────────

/// 出现更高优先级选择窗口（非阶段指令）时，本地弹层是否应当让位。
final needsHigherPriorityDismissProvider = Provider<bool>((ref) {
  final select = ref.watch(selectProvider);
  final hasHigherPriorityOverlay =
      select.currentSelect != null && !select.hasPhaseCommand;
  if (!hasHigherPriorityOverlay) return false;
  if (ref.watch(selectPromptModeProvider) == SelectPromptMode.inline) {
    // 就地选择允许查看公开卡；仅操作菜单需要让位，不能每帧清空检视器。
    return ref.watch(actionMenuProvider) != null;
  }
  return ref.watch(anyOverlayOpenProvider);
}, dependencies: [selectProvider, selectPromptModeProvider, actionMenuProvider, anyOverlayOpenProvider]);
