import 'dart:async';

import 'package:applog/console.dart' as console;
import 'package:duelink/duelink.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../states/card_confirm_state.dart';
import 'duel_board_provider.dart';
import 'duel_card_info_provider.dart';

part 'card_confirm_provider.g.dart';

/// 卡片确认的 Notifier：持有 MSG_CONFIRM_* 的**呈现分发**（高亮 / 浮动预览 /
/// 确认面板）与自动消退计时器。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
///
/// 确认面板是**队列**而非单槽位：连续多条确认消息（连锁中多次展示卡）
/// 时，新面板在 [_panelQueue] 排队，用户关闭当前面板后自动接续展示，
/// 不再出现「未确认的面板被最新面板直接覆盖」。
@Riverpod(keepAlive: true)
class CardConfirmNotifier extends _$CardConfirmNotifier {
  /// 浮动预览（卡组/额外顶部逐卡轮播）的计时器。
  Timer? _floatTimer;

  /// 场上/手牌高亮 → 弹面板的揭示计时器。
  Timer? _revealTimer;

  /// 揭示完成时要弹出的面板（高亮 1.5s 后展示）；null = 纯高亮。
  ConfirmPanel? _pendingRevealPanel;

  /// 排队等待展示的确认面板（当前面板关闭后按序接续）。
  final List<ConfirmPanel> _panelQueue = [];

  /// 我方引擎玩家编号：MSG_START 时按 isPlayer0 登记。
  ///
  /// 本层只需要它判断「展示的卡属于我方还是对方」，不必再读 board
  ///（board 的编号要等它自己的 applyStart 落定）。
  int myController = 0;

  /// MSG_START：登记座位（确认队列/浮动卡由编排层另行清理）。
  void applyStart(MsgStart msg) {
    resetForNewDuel();
    myController = msg.isPlayer0 ? 0 : 1;
  }

  @override
  CardConfirmState build() {
    ref.onDispose(() {
      _floatTimer?.cancel();
      _revealTimer?.cancel();
    });
    return const CardConfirmState();
  }

  /// MSG_CONFIRM_* 的呈现分发：先同步卡数据与战报（对局事实），
  /// 再按消息类型与卡所在区域选择高亮 / 浮动预览 / 确认面板。
  ///
  /// 从 router 收口过来：这一整段都是「怎么展示确认」的知识（标题归属、
  /// 里侧卡高亮、1.5s 揭示后接面板、队列接续），router 只该负责把消息
  /// 交给本层。
  void handleConfirmCards(int func, MsgConfirmCards msg) {
    final cardInfoN = ref.read(duelCardInfoProvider.notifier);
    final boardN = ref.read(duelBoardProvider.notifier);
    cardInfoN.preloadCardInfos(msg.cards.map((card) => card.code));
    for (final card in msg.cards) {
      boardN.syncConfirmedCard(card);
    }
    // 展示归属按卡的 controller 判定：MSG_CONFIRM_* 的 player 是
    // 「确认（查看）方」而非卡的持有方——对方效果向我展示其卡片时
    // player 仍是我方，按 player 会把标题误写成「我方 展示的卡片」。
    final owner =
        (msg.cards.isNotEmpty ? msg.cards.first.controller : msg.player) ==
            myController
        ? '我方'
        : '对方';
    final zoneLabel = switch (func) {
      MSG_CONFIRM_DECKTOP => '卡组顶部卡片',
      MSG_CONFIRM_EXTRATOP => '额外卡组顶部卡片',
      _ => '卡片',
    };
    ref.read(duelBoardProvider.notifier).revealDeckToHandDraw(msg.cards);
    if (msg.skipPanel == 1) {
      console.log('Confirm cards: skip panel, only highlight.');
      return;
    }
    console.log(
      'Confirm cards: func=$func, count=${msg.count}, skipPanel=${msg.skipPanel}',
    );
    flushPending();

    if (func == MSG_CONFIRM_DECKTOP || func == MSG_CONFIRM_EXTRATOP) {
      final codes = msg.cards.map((card) => card.code).toList();
      final isExtra = func == MSG_CONFIRM_EXTRATOP;
      if (codes.length > 1) {
        // 多张：用确认面板一次性铺开全部卡。逐张浮动轮播任一时刻只能
        // 看到一张，玩家无法同时查看多张确认卡（如「卡组顶部 3 张」）。
        showConfirmPanel(title: '$owner $zoneLabel', codes: codes);
      } else {
        showFloatPreview(codes, msg.player, isExtra: isExtra);
      }
      return;
    }

    final fieldSlotKeys = <String>{};
    final handSequences = <int>{};
    int? handOwner;
    final panelCodes = <int>{};

    for (final card in msg.cards) {
      final location = card.location;
      final controller = card.controller;
      final sequence = card.sequence;

      if ((location & (CARD_ZONE_DECK | CARD_ZONE_EXTRA)) != 0) {
        final isDeck = (location & CARD_ZONE_DECK) != 0;
        if (msg.count == 1) {
          showFloatPreview(
            msg.cards.map((card) => card.code).toList(),
            msg.player,
            isExtra: !isDeck,
          );
          return;
        }
        panelCodes.add(card.code);
      } else if (boardN.faceDownSlotKeyAt(controller, location, sequence)
          case final key?) {
        if (card.code > 0) fieldSlotKeys.add(key);
      } else if ((location & CARD_ZONE_HAND) != 0) {
        // The player viewing a reveal may differ from the hand owner.
        if (card.code <= 0) continue;
        handOwner ??= controller;
        if (handOwner == controller) {
          handSequences.add(sequence);
        } else {
          panelCodes.add(card.code);
        }
      }
    }

    if (fieldSlotKeys.isNotEmpty || handSequences.isNotEmpty) {
      console.log(
        'Confirm cards: highlight field=${fieldSlotKeys.length} hand=${handSequences.length} panel=${panelCodes.length}',
      );
      scheduleConfirmedReveal(
        fieldSlotKeys: fieldSlotKeys,
        handSequences: handSequences,
        handOwner: handOwner ?? msg.player,
        panelCodes: panelCodes,
        title: '$owner 展示的卡片',
      );
    } else if (panelCodes.isNotEmpty) {
      console.log('Confirm cards: show panel only, count=${panelCodes.length}');
      showConfirmPanel(title: '$owner 展示的卡片', codes: panelCodes.toList());
    }
    return;
  }

  /// 新的确认消息到达时由协调器调用：未决的揭示**立即结算**
  /// （其面板入队而不是随计时器取消被丢弃），浮动预览停表。
  void flushPending() {
    _floatTimer?.cancel();
    _floatTimer = null;
    // 新确认消息会打断正在展示的卡组顶/额外顶浮卡：停表的同时必须清掉
    // 浮卡状态。只取消 timer 不清 floatPreviewCodes，浮卡会永远停在屏幕上
    // （新消息若是场上/手牌高亮，不会走 showFloatPreview 覆盖它）。
    if (state.floatPreviewCodes.isNotEmpty || state.floatPreviewIndex != 0) {
      state = state.copyWith(floatPreviewCodes: const [], floatPreviewIndex: 0);
    }
    _completeReveal();
  }

  /// 卡组顶部/额外顶部的浮动预览：notifier 是唯一计时源。
  ///
  /// 时序与旧实现总时长一致（count × interval + 500ms）：
  /// 每卡一档（≤5 张 750ms/张，>5 张 200ms/张），每档把
  /// [CardConfirmState.floatPreviewIndex] 从 0 起逐卡 +1；
  /// 最后一卡展示完毕后再留 500ms 收尾，然后清空预览并把下标归零。
  /// UI（ConfirmFloatingCard.currentIndex）只渲染该下标，不再自行计时。
  void showFloatPreview(List<int> codes, int owner, {required bool isExtra}) {
    _floatTimer?.cancel();
    state = state.copyWith(
      floatPreviewCodes: codes,
      floatPreviewOwner: owner,
      floatPreviewIsExtra: isExtra,
      floatPreviewIndex: 0,
    );

    final count = codes.length;
    if (count == 0) return;
    final interval = count > 5 ? 200 : 750;
    _floatTimer = Timer.periodic(Duration(milliseconds: interval), (timer) {
      final previewCodes = state.floatPreviewCodes;
      if (previewCodes.isEmpty) {
        // 预览已被其他路径（dismiss/reset）清空：兜底停表。
        timer.cancel();
        return;
      }
      final nextIndex = state.floatPreviewIndex + 1;
      if (nextIndex >= previewCodes.length) {
        // 最后一卡已展示完整一档：+500ms 收尾后清空并归零。
        timer.cancel();
        _floatTimer = Timer(
          const Duration(milliseconds: 500),
          _clearFloatPreview,
        );
        return;
      }
      state = state.copyWith(floatPreviewIndex: nextIndex);
    });
  }

  /// 清空浮动预览并把展示下标归零。
  void _clearFloatPreview() {
    state = state.copyWith(floatPreviewCodes: const [], floatPreviewIndex: 0);
  }

  /// 场上/手牌确认高亮：先高亮 1.5s，消退后若还有卡组/额外的卡
  /// 需要展示，再把面板送入队列（当前有面板打开时排队接续）。
  void scheduleConfirmedReveal({
    required Set<String> fieldSlotKeys,
    required Set<int> handSequences,
    required int handOwner,
    required Set<int> panelCodes,
    required String title,
  }) {
    // 上一条确认的未决揭示先结算（其面板入队），避免被本条覆盖丢失。
    flushPending();
    _pendingRevealPanel = panelCodes.isEmpty
        ? null
        : ConfirmPanel(title: title, codes: panelCodes.toList());
    state = state.copyWith(
      confirmedFieldSlotKeys: fieldSlotKeys,
      confirmedHandSequences: handSequences,
      confirmedHandOwner: handOwner,
    );

    _revealTimer = Timer(const Duration(milliseconds: 1500), _completeReveal);
  }

  /// 揭示完成：消退高亮，待弹面板送入面板队列。
  void _completeReveal() {
    _revealTimer?.cancel();
    _revealTimer = null;
    final panel = _pendingRevealPanel;
    _pendingRevealPanel = null;
    state = state.copyWith(
      confirmedFieldSlotKeys: const {},
      confirmedHandSequences: const {},
      confirmedHandOwner: 0,
    );
    if (panel != null) _offerPanel(panel);
  }

  /// 直接弹出确认面板（无场上/手牌高亮前置时）；当前有面板打开时排队。
  void showConfirmPanel({required String title, required List<int> codes}) {
    _offerPanel(ConfirmPanel(title: title, codes: codes));
  }

  /// 面板入队：无面板在展示时立即展示，否则排队等当前面板关闭。
  void _offerPanel(ConfirmPanel panel) {
    if (state.confirmPanel == null) {
      state = state.copyWith(confirmPanel: panel);
    } else {
      _panelQueue.add(panel);
    }
  }

  /// 关闭确认弹窗（服务端已在收到消息时自动确认）。
  /// 同时清空浮动预览并把展示下标归零（浮动计时器一并取消）；
  /// 队列中还有面板时自动接续展示下一个。
  void dismissConfirmPanel() {
    _floatTimer?.cancel();
    state = state.copyWith(
      confirmPanel: null,
      confirmedFieldSlotKeys: const {},
      confirmedHandSequences: const {},
      confirmedHandOwner: 0,
      floatPreviewCodes: const [],
      floatPreviewIndex: 0,
    );
    if (_panelQueue.isNotEmpty) {
      state = state.copyWith(confirmPanel: _panelQueue.removeAt(0));
    }
  }

  /// 写入某位玩家的公开卡组顶（[code] <= 0 视为「未知/已失效」→ 清空）。
  ///
  /// 按引擎玩家号存，本层不需要知道「谁是我方」——那是消费方的视角。
  void setDeckTop({
    required int player,
    required int code,
    bool isReversed = false,
  }) {
    final tops = Map<int, DeckTopInfo>.of(state.deckTops);
    if (code > 0) {
      tops[player] = DeckTopInfo(code: code, isReversed: isReversed);
    } else {
      tops.remove(player);
    }
    state = state.copyWith(deckTops: tops);
  }

  /// 洗切/抽卡/从卡组移动后清掉该玩家的卡组顶（牌序已变，旧顶卡失效）。
  void clearDeckTopFor(int player) {
    if (!state.deckTops.containsKey(player)) return;
    final tops = Map<int, DeckTopInfo>.of(state.deckTops)..remove(player);
    state = state.copyWith(deckTops: tops);
  }

  /// 整场快照重建（MSG_RELOAD_FIELD）：所有卡组顶作废。
  void clearDeckTops() {
    if (state.deckTops.isEmpty) return;
    state = state.copyWith(deckTops: const {});
  }

  /// MSG_DECK_TOP：卡组顶被公开（与 MSG_CONFIRM_* 同属「披露一张卡」）。
  ///
  /// 卡组顶这份状态归本层：披露语义、失效时机（洗切/抽卡/移动）都在这里，
  /// 不再由 board 持有、再由本层去写它。
  void handleDeckTop(MsgDeckTop msg) {
    final tops = Map<int, DeckTopInfo>.of(state.deckTops);
    if (msg.code > 0) {
      tops[msg.player] = DeckTopInfo(
        code: msg.code,
        isReversed: msg.isReversed,
      );
    } else {
      tops.remove(msg.player);
    }
    state = state.copyWith(
      deckTops: tops,
      deckTopRevealPlayer: msg.player,
      deckTopRevealTick: state.deckTopRevealTick + 1,
    );
  }

  /// MSG_REVERSE_DECK：整副卡组翻开展示。
  ///
  /// 与确认同属「把卡摊给玩家看」：内容（谁的、翻了哪些卡）留在这里，
  /// 牌序仍由服务端维护，不参与牌堆建模。
  void handleReverseDeck(MsgReverseDeck msg) {
    state = state.copyWith(
      revealedDeckPlayer: msg.player,
      revealedDeckCards: msg.cards,
      reverseDeckPlayer: msg.player,
      reverseDeckTick: state.reverseDeckTick + 1,
    );
  }

  /// 新对局开始（MSG_START）：清空全部确认呈现与面板队列——
  /// 上一局未看完的确认面板不带进新局。
  void resetForNewDuel() {
    _panelQueue.clear();
    _pendingRevealPanel = null;
    _revealTimer?.cancel();
    _revealTimer = null;
    // 上一局的公开卡组顶/翻牌内容不带进新局。
    state = state.copyWith(
      deckTops: const {},
      revealedDeckPlayer: null,
      revealedDeckCards: const [],
    );
    dismissConfirmPanel();
  }
}
