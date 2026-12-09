// 动作菜单派生 Provider：把「当前窗口 + 选中态」派生为可执行菜单条目。
//
// 从 duel_field_derived.dart 拆出（phaseActions / handActionMenu /
// phaseActionMenu / fieldActionMenu 四个 provider 及实现）。动作解析的纯函数
// 在 action_resolve.dart，本文件只负责「订阅哪些子状态 → 组装哪个菜单」。
//
// ⚠️ 维护约定（两处易碎的隐式约束，改动时务必遵守）：
// 1. 派生 provider 一律手写 `Provider(...)` 并显式声明 `dependencies:`
//    （列出所有 ref.watch/read 的房间级 provider）。riverpod_generator
//    不会从函数体推导 dependencies（生成恒为 null），缺了它 provider
//    会解析到根容器、读到根容器的空状态而不是房间 scope 的 override
//    （announce_modal_scope_test.dart 是本类问题的回归兜底）。
// 2. onTap 闭包通过 `ref.read(xxxProvider.notifier)` 捕获 Notifier 实例；
//    依赖「四个子状态 Provider 在房间 scope 内实例稳定」这一前提。
//
// 订阅粒度：只用 myController 的 provider 用 select 收窄（动作解析除
// myController 外不读 board 其它字段）；手牌菜单还要读 selfHand 的长度与
// 卡码，因此整块 watch。
//
// 卡信息依赖：菜单 label 依赖卡名/卡种（发动/盖放文案、坏兽特召去向），
// 卡图与卡信息是异步入库的，因此两个菜单 provider 都必须 watch
// duelCardInfoProvider 的 version 才会在入库后刷新；只 read notifier 会
// 停留在「卡信息为 null」的旧文案上。

import 'package:applog/console.dart' as console;

import 'package:flutter/foundation.dart';
import 'package:resource_data/card_info.dart' as pkg;

import '../states/duel_board_state.dart';
import '../states/duel_menu.dart';
import '../states/playmat_resolved_action.dart';
import '../../util/action_resolve.dart';
import 'duel_board_provider.dart';
import 'duel_card_info_provider.dart';
import 'field_overlay_provider.dart';
import 'select_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ──────────────────────────────────────────
// 派生 Provider（手写 + 显式 dependencies，见文件头维护约定第 1 条）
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
    fieldOverlayProvider,
    duelCardInfoProvider,
  ],
);

/// 阶段菜单条目（阶段灯点击后的弹层内容）。
final phaseActionMenuProvider = Provider<List<ActionMenuEntry>>(
  (ref) => _phaseActionMenu(ref),
  dependencies: [
    phaseActionsProvider,
    selectProvider,
    fieldOverlayProvider,
  ],
);

/// 场上选中卡的操作菜单条目。
final fieldActionMenuProvider = Provider<List<ActionMenuEntry>>(
  (ref) => _fieldActionMenu(ref),
  dependencies: [
    duelBoardProvider,
    selectProvider,
    fieldOverlayProvider,
    duelCardInfoProvider,
  ],
);

// ──────────────────────────────────────────
// 实现
// ──────────────────────────────────────────

/// 菜单条目 onTap 的共享「已解析动作 → 回包并清选中态」逻辑。
///
/// 场上菜单与区域浏览器菜单（multi_card_provider.dart）共用。
void dispatchResolvedAction(
  PlaymatResolvedAction action, {
  required SelectNotifier selectN,
  required FieldOverlayNotifier overlayN,
  bool closeMultiCardInspector = false,
}) {
  if (kDebugMode) {
    console.log('dispatchResolvedAction: ${action.kind} ${action.label}');
  }
  if (!selectN.respondCurrentCommand(action.response)) {
    return;
  }
  overlayN.clearAfterResolvedAction(closeMultiCardInspector: closeMultiCardInspector);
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
  // 只订阅 myController：resolvePhaseActions 除 myController 外不读 board
  // 其它字段，整块 watch 会让每次场地变动都重建阶段动作。
  ref.watch(duelBoardProvider.select((s) => s.myController));
  final board = ref.read(duelBoardProvider);
  final select = ref.watch(selectProvider);
  return resolvePhaseActions(select, board);
}

List<ActionMenuEntry> _handActionMenu(Ref ref) {
  // 要读 selfHand 的长度与卡码，无法按字段收窄，保持整块 watch。
  final board = ref.watch(duelBoardProvider);
  final select = ref.watch(selectProvider);
  final overlay = ref.watch(fieldOverlayProvider);
  // 卡信息异步入库后刷新文案（发动/盖放、坏兽特召去向）。
  ref.watch(duelCardInfoProvider.select((s) => s.version));
  final cardInfoN = ref.read(duelCardInfoProvider.notifier);
  final selectN = ref.read(selectProvider.notifier);
  final overlayN = ref.read(fieldOverlayProvider.notifier);

  final selectedSequence = overlay.selectedHandSequence;
  if (selectedSequence == null ||
      selectedSequence < 0 ||
      selectedSequence >= board.selfHand.length) {
    return const [];
  }
  final cardInfo = _cardInfoForHandSequence(
    selectedSequence,
    board,
    cardInfoN,
  );
  final actions = handActionsForSequence(selectedSequence, select, board);
  final labels = disambiguateActionLabels(actions, cardInfo);
  return [
    for (var i = 0; i < actions.length; i++)
      ActionMenuEntry(
        label: labels[i],
        onTap: () {
          overlayN.clearHandSelectionAndClosePhaseMenu();
          selectN.respondCurrentCommand(actions[i].response);
        },
      ),
  ];
}

List<ActionMenuEntry> _phaseActionMenu(Ref ref) {
  final selectN = ref.read(selectProvider.notifier);
  final overlayN = ref.read(fieldOverlayProvider.notifier);
  return ref
      .watch(phaseActionsProvider)
      .map(
        (action) => ActionMenuEntry(
          label: action.label,
          onTap: () {
            overlayN.closePhaseMenu();
            selectN.respondCurrentCommand(action.response);
          },
        ),
      )
      .toList(growable: false);
}

List<ActionMenuEntry> _fieldActionMenu(Ref ref) {
  // 只订阅 myController：resolveFieldActions 除 myController 外不读 board
  // 其它字段。
  ref.watch(duelBoardProvider.select((s) => s.myController));
  final board = ref.read(duelBoardProvider);
  final select = ref.watch(selectProvider);
  final overlay = ref.watch(fieldOverlayProvider);
  // 卡信息异步入库后刷新文案（发动/盖放、坏兽特召去向）。
  ref.watch(duelCardInfoProvider.select((s) => s.version));
  final cardInfoN = ref.read(duelCardInfoProvider.notifier);
  final selectN = ref.read(selectProvider.notifier);
  final overlayN = ref.read(fieldOverlayProvider.notifier);

  final fieldCard = overlay.selectedFieldCard;
  if (fieldCard == null) {
    return const [];
  }
  final cardInfo = cardInfoN.getCardInfo(fieldCard.code);
  final actions = resolveFieldActions(fieldCard, select, board);
  final labels = disambiguateActionLabels(actions, cardInfo);
  return [
    for (var i = 0; i < actions.length; i++)
      ActionMenuEntry(
        label: labels[i],
        onTap: () => dispatchResolvedAction(
          actions[i],
          selectN: selectN,
          overlayN: overlayN,
        ),
      ),
  ];
}
