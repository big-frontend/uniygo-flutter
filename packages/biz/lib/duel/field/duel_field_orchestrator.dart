import 'package:biz/duel/field/select_provider.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'duel_board_provider.dart';
import 'duel_chain_provider.dart';
import 'duel_effect_provider.dart';
import 'duel_hud_provider.dart';
import 'duel_log_provider.dart';

/// 战场消息编排层：跨多个子 provider 的复合消息在这里按顺序分发。
///
/// 拆分后状态被四个子 notifier 持有，每条 MSG_* 只落它该落的字段：
/// - 只写一个子 provider 的消息，直接调对应子 notifier（不经本层）；
/// - 同时写两个及以上子 provider 的复合消息，由本层按「事实先、表现后」
///   的顺序逐个调用子 notifier，保证派生方看到的是自洽快照。
///
/// 本类不是 provider、不持有 state，只在需要的那一次调用里按 ref 取
/// notifier（ref.read 不登记依赖，避免与子 notifier 的 build 形成环）。
class DuelFieldOrchestrator {
  /// 直接用容器构造（provider 侧与 widget 侧都适用）。
  DuelFieldOrchestrator(this.container);

  /// provider 内部（Ref）入口：Ref 自身暴露 container，无需再取 context。
  DuelFieldOrchestrator.fromRef(Ref ref) : container = ref.container;

  /// widget 侧入口：WidgetRef 不暴露 container，从同一 ProviderScope 取。
  ///
  /// 用 listen: false 取容器——编排层只做一次性分发，不建立订阅，
  /// 与内部统一用 container.read 的口径一致。
  factory DuelFieldOrchestrator.fromWidget(
    WidgetRef ref,
    BuildContext context,
  ) => DuelFieldOrchestrator(
    ProviderScope.containerOf(context, listen: false),
  );

  /// 状态容器：只取 notifier，不 watch（避免与子 notifier 的 build 成环）。
  final ProviderContainer container;

  DuelBoardNotifier get board => container.read(duelBoardProvider.notifier);
  DuelHudNotifier get hud => container.read(duelHudProvider.notifier);
  DuelEffectNotifier get effect => container.read(duelEffectProvider.notifier);
  DuelChainNotifier get chain => container.read(duelChainProvider.notifier);
  DuelLogNotifier get log => container.read(duelLogProvider.notifier);
  SelectNotifier get select => container.read(selectProvider.notifier);

  // ──────────────────────────────────────────
  // 开局 / 胜负
  // ──────────────────────────────────────────

  /// MSG_START（首局或 Match 局间）：事实(state)全部重置后清表现残留。
  ///
  /// 顺序：board（身份/卡组/场地）→ hud（LP/回合/结果）→ effect（动画
  /// 队列信号）→ chain（连锁栈）→ 战报。先写事实再清表现，避免表现层
  /// 在新快照到达前先收到一个「空表现 + 旧事实」的中间态。
  void handleStart(dynamic data) {
    final msg = data as MsgStart;
    board.applyStart(msg);
    select.myController = msg.isPlayer0 ? 0 : 1;
    hud.applyStart(msg);
    effect.clearForNewDuel();
    chain.clearForNewDuel();
    log.addLog('决斗开始。');
  }

  /// MSG_WIN：先停表（hud 计时 / effect 战斗演出），再落胜负结果。
  ///
  /// 定时器分属两个 notifier，必须由本层统一回收：任何一方继续跑，
  /// 都会在胜负已分后继续写状态（倒计时数字还在跳 / 900ms 后清演出）。
  void handleWin(MsgWin msg) {
    hud.cancelTimeLimitTimer();
    effect.cancelBattlePresentationTimer();
    hud.applyWin(msg);
  }

  // ──────────────────────────────────────────
  // 抽卡 / 移动 / 洗切
  // ──────────────────────────────────────────

  /// MSG_DRAW：手牌/卡组计数归 board，抽卡动画事件归 effect。
  ///
  /// 动画事件的卡密由 board 算好（对方抽卡为 0 占位，隐私边界在 board），
  /// turnCount 取自 hud。
  void applyDraw(MsgDraw msg) {
    final codes = board.applyDraw(msg);
    effect.emitDrawAnimation(
      player: msg.player,
      codes: codes,
      // turnCount 是 hud 字段：read 取值（不 watch、不碰 notifier 的
      // protected state），编排层只在这一刻拼装参数。
      turnCount: container.read(duelHudProvider).turnCount,
    );
  }

  /// MSG_MOVE：场地/区域事实全部由 board 一次合成，随后补抽卡动画。
  ///
  /// 对方「卡组→手牌」走抽卡动画管线（board 返回展示方），其余移动已在
  /// board 内生成 CardMoveEvent，effect 不再重复发事件。
  void applyMove(MsgMove msg) {
    final drawPlayer = board.applyMove(msg);
    if (drawPlayer != null) {
      effect.emitDrawAnimation(
        player: drawPlayer,
        codes: const [0],
        turnCount: container.read(duelHudProvider).turnCount,
      );
    }
  }

  /// MSG_RELOAD_FIELD：整包快照重建（场地 + 双方 LP）。
  void applyReloadField(MsgReloadField msg) {
    final lp = board.applyReloadField(msg);
    // 快照里没有该侧时传 null，hud 侧保持现有 LP（与旧的「缺失即保留」一致）。
    hud.applyReloadLp(selfLp: lp.selfLp, opponentLp: lp.opponentLp);
  }

  /// MSG_SHUFFLE_HAND：手牌内容归 board，洗牌抖动信号归 effect。
  void applyShuffleHand(MsgShuffleHand msg) {
    board.applyShuffleHand(msg);
    effect.emitHandShuffle(msg.player);
  }

  /// 本地洗切自己的手牌：board 重排（<2 张不动），成功才抖一次。
  void shuffleSelfHand() {
    if (!board.shuffleSelfHand()) return;
    effect.emitHandShuffle(container.read(duelBoardProvider).myController);
  }

  /// MSG_SHUFFLE_DECK：洗切 tick 归 effect，卡组顶信息归 board。
  void handleShuffleDeck(dynamic data) {
    final msg = data as MsgShuffleDeck;
    log.addLog('洗切了卡组。', player: msg.player);
    effect.applyDeckShuffle(msg.player);
    board.clearDeckTopFor(msg.player);
  }

  // ──────────────────────────────────────────
  // 战斗
  // ──────────────────────────────────────────

  /// MSG_BATTLE：攻守写回 board，演出信息牌 + 战报走 effect。
  ///
  /// 顺序不能反：演出牌的名字/攻守是照场上（board）最新卡面算的。
  void handleBattle(MsgBattle msg) {
    board.applyBattle(msg);
    effect.applyBattlePresentation(msg);
  }
}
