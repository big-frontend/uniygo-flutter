import 'dart:async';

import 'package:applog/console.dart' as console;

import 'package:duelink/duelink.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../util/field_zone_key.dart';
import 'duel_board_provider.dart';
import 'duel_card_info_provider.dart';
import 'duel_log_provider.dart';
import '../states/duel_effect_state.dart';

part 'duel_effect_provider.g.dart';

// ──────────────────────────────────────────
// Notifier：只写 DuelEffectState
// ──────────────────────────────────────────

/// 纯表现事件的 Notifier：召唤/抽卡/洗切/战斗演出的 tick 与事件快照。
///
/// 拆分自原 `DuelFieldNotifier`。写这里的事件 tick 都是表现层的
/// 「单调序号」；读 board 只用于算出该播什么（谁抽的卡、场上有哪张卡、
/// 谁是本机），不写 board 字段。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
@Riverpod(keepAlive: true)
class DuelEffectNotifier extends _$DuelEffectNotifier {
  Timer? _battlePresentationTimer;

  /// 战报另立 provider：本类只做转发。
  DuelLogNotifier get _log => ref.read(duelLogProvider.notifier);

  @override
  DuelEffectState build() {
    // 演出计时器必须随 provider 一起回收，否则房间销毁后仍会写已废弃的
    // notifier（Riverpod 会抛「使用已 dispose 的 notifier」）。
    ref.onDispose(() => _battlePresentationTimer?.cancel());
    return const DuelEffectState();
  }

  /// 卡名/战报都归 board：这里只做调用转发。
  DuelCardInfoNotifier get _cardInfo => ref.read(duelCardInfoProvider.notifier);

  DuelBoardNotifier get _board => ref.read(duelBoardProvider.notifier);

  // ──────────────────────────────────────────
  // 新对局清理 / 计时器
  // ──────────────────────────────────────────

  /// 新对局开始：清空上一局残留的抽卡动画与战斗演出。
  ///
  /// 页面以「drawAnimationEvent 变为 null」作为清空本地动画队列的信号；
  /// battlePresentation/lastAttack* 属 per-duel 表现态，Match 局间重开
  /// 必须清掉（900ms 清理计时器可能还没触发，残留 key 会让下一局首个
  /// 同 key 攻击被字符串 diff 吞掉）。
  /// 我方引擎玩家编号：MSG_START 时按 isPlayer0 登记，之后本层自己判断归属，
  /// 不再每个方法都从 board 现取（board 变化会把「谁是我」抖动进来）。
  int myController = 0;

  /// MSG_START：登记座位 + 清掉上一局的动效信号。
  void applyStart(MsgStart msg) {
    myController = msg.isPlayer0 ? 0 : 1;
    clearForNewDuel();
  }

  void clearForNewDuel() {
    state = state.copyWith(
      drawAnimationEvent: null,
      drawAnimationTick: 0,
      battlePresentation: null,
      lastAttackFrom: null,
      lastAttackTo: null,
    );
  }

  /// 对局结束：停掉战斗演出的清理计时器（胜负已分，不必再演出）。
  void cancelBattlePresentationTimer() {
    _battlePresentationTimer?.cancel();
    _battlePresentationTimer = null;
  }

  void scheduleBattlePresentationClear({
    Duration delay = const Duration(milliseconds: 900),
  }) {
    _battlePresentationTimer?.cancel();
    _battlePresentationTimer = Timer(delay, () {
      state = state.copyWith(
        battlePresentation: null,
        lastAttackFrom: null,
        lastAttackTo: null,
      );
    });
  }

  // ──────────────────────────────────────────
  // 抽卡 / 洗手牌 / 洗切信号
  // ──────────────────────────────────────────

  /// 抽卡动画事件：id 取本 provider 的单调 tick，展示层按 tick diff 消费
  /// （播放中到达的新事件由页面侧 FIFO 队列排队）。
  ///
  /// [codes] 由 board 算好（对方抽卡为 0 占位，隐私只到 board 为止），
  /// [turnCount] 是 status 字段，由编排层传入。
  void emitDrawAnimation({
    required int player,
    required List<int> codes,
    required int turnCount,
  }) {
    final event = DrawAnimationEvent(
      id: state.drawAnimationTick + 1,
      player: player,
      codes: codes,
      turnCount: turnCount,
    );
    state = state.copyWith(
      drawAnimationEvent: event,
      drawAnimationTick: event.id,
    );
  }

  /// MSG_CONFIRM_CARDS 揭示对手刚检索到手牌的卡时，更新当前动画事件为可见。
  void revealDeckToHandDraw(List<CardInfo> cards) {
    final current = state.drawAnimationEvent;
    if (current == null || current.player == myController) return;
    for (final card in cards) {
      if (card.controller == current.player &&
          (card.location & CARD_ZONE_HAND) != 0 &&
          card.code > 0) {
        state = state.copyWith(
          drawAnimationEvent: current.copyWith(
            codes: [card.code],
            revealCard: true,
          ),
        );
        return;
      }
    }
  }

  /// 洗手牌抖动信号：手牌内容归 board，这里只递增 tick 驱动动画。
  void emitHandShuffle(int player) {
    state = state.copyWith(
      handShufflePlayer: player,
      handShuffleTick: state.handShuffleTick + 1,
    );
  }

  /// MSG_SWAP：场上交换（位置变化由后续 MOVE 体现，这里只推「抖一下」）。
  void emitSwap() {
    state = state.copyWith(swapTick: state.swapTick + 1);
  }

  /// MSG_SWAP_GRAVE_DECK：墓地与卡组交换（[player] 的一对区域之间飞牌）。
  void emitSwapGraveDeck(int player) {
    state = state.copyWith(
      graveDeckSwapPlayer: player,
      graveDeckSwapTick: state.graveDeckSwapTick + 1,
    );
  }

  /// MSG_TAG_SWAP：Tag 换人（手牌重排 + 卡组顶公开 + 计数变化）。
  void emitTagSwap(int player) {
    state = state.copyWith(
      tagSwapPlayer: player,
      tagSwapTick: state.tagSwapTick + 1,
    );
  }

  /// MSG_MATCH_KILL：对局被服务器终止。
  void emitMatchKill(int value) {
    state = state.copyWith(
      matchKillValue: value,
      matchKillTick: state.matchKillTick + 1,
    );
  }

  /// MSG_AI_NAME：对手 AI 名称（落到 HUD 名牌）。
  void emitAiName(String name) {
    state = state.copyWith(aiName: name, aiNameTick: state.aiNameTick + 1);
  }

  /// MSG_SIBYL_NAME：神托昵称（替换双方名牌文案）。
  void emitSibylName({required String self, required String opp}) {
    state = state.copyWith(
      sibylSelfName: self,
      sibylOppName: opp,
      sibylNameTick: state.sibylNameTick + 1,
    );
  }

  /// MSG_DECK_TOP（卡组顶被公开）的动效信号。
  ///
  /// 卡组顶内容（哪张、是否里侧）归确认层（cardConfirmProvider.deckTops）；
  /// 这里只推「该播一次翻开脉冲」的信号。
  void emitDeckTopReveal(int player) {
    state = state.copyWith(
      deckTopRevealPlayer: player,
      deckTopRevealTick: state.deckTopRevealTick + 1,
    );
  }

  /// MSG_REVERSE_DECK（整副卡组翻开展示）的动效信号。
  void emitReverseDeck(int player) {
    state = state.copyWith(
      reverseDeckPlayer: player,
      reverseDeckTick: state.reverseDeckTick + 1,
    );
  }

  /// MSG_SHUFFLE_SET_CARD（盖放卡换位）的动效信号。
  ///
  /// 卡位内容归洗切层（duelShuffleProvider.setCardShuffleFrom），
  /// 这里只推「该播一次换位动效」。
  void emitSetCardShuffle(List<CardLocation> locations) {
    // 卡位 key 由 board 的 fieldCardKey 统一算（zone/sequence 归一化在那边），
    // 播放层拿到就能直接定位卡槽。
    final board = ref.read(duelBoardProvider);
    state = state.copyWith(
      setCardShuffleTick: state.setCardShuffleTick + 1,
      setCardShuffleKeys: [
        for (final loc in locations)
          board.fieldCardKey(loc.controller, loc.location, loc.sequence),
      ],
    );
  }

  /// MSG_SHUFFLE_DECK（主卡组洗切）信号：全局 + 按侧 tick 一起前进。
  void applyDeckShuffle(int player) {
    state = state.withDeckShuffle(player, myController);
  }

  /// 处理洗额外卡组消息（MSG_SHUFFLE_EXTRA）。
  void handleShuffleExtra(MsgShuffleExtra msg) {
    // [MsgShuffleExtra.cards] 是洗后的额外卡组顺序：额外卡组虽然是公开区，
    // 但牌序不参与任何渲染/判定（TAG_SWAP 写入的 extraCodes 只用来显示
    // 张数与翻牌），所以这里只取 count 写战报，不落地卡密。
    _log.addLog('洗切了额外卡组（${msg.count} 张）。', player: msg.player);
    state = state.withExtraShuffle(msg.player, myController);
  }

  // ──────────────────────────────────────────
  // 召唤 / 盖放
  // ──────────────────────────────────────────

  /// 召唤中（MSG_SUMMONING 等）：只记待完成的槽位，完成后才播特效。
  String? handleSummoning(dynamic data) {
    final msg = data as MsgSummoning;
    state = state.copyWith(
      lastSummonKey: zoneKeyOf(
        msg.location.controller,
        msg.location.location,
        msg.location.sequence,
      ),
    );
    unawaited(_cardInfo.ensureCardInfo(msg.code));
    final name = _cardInfo.getCardInfo(msg.code)?.name ?? '怪兽';
    return name;
  }

  void handleSummonPreparing(
    int code,
    CardLocation location, {
    required String actionLabel,
  }) {
    state = state.copyWith(
      lastSummonKey: zoneKeyOf(
        location.controller,
        location.location,
        location.sequence,
      ),
    );
    if (code > 0) {
      unawaited(_cardInfo.ensureCardInfo(code));
    }
    final name = _cardInfo.getCardInfo(code)?.name ?? '怪兽';
    _log.addLog('正在$actionLabel $name。', player: location.controller);
  }

  void handleSummonFinished(String actionLabel) {
    final key = state.lastSummonKey;
    final name = key != null
        ? ref.read(duelBoardProvider).fieldCards[key]?.name ?? '怪兽'
        : '怪兽';
    if (key != null) {
      _emitSummonEffect(key, actionLabel);
    }
    final player = key != null
        ? ref.read(duelBoardProvider).fieldCards[key]?.controller
        : null;
    state = state.copyWith(lastSummonKey: null);
    _log.addLog('$name $actionLabel成功。', player: player);
  }

  /// 依据完成消息与卡数据推断特效类型并发事件（SUMMONED 时机播放）。
  void _emitSummonEffect(String slotId, String actionLabel) {
    final code = ref.read(duelBoardProvider).fieldCards[slotId]?.code ?? 0;
    final type = resolveSummonEffectType(
      actionLabel,
      code > 0 ? _cardInfo.getCardInfo(code) : null,
    );
    state = state.copyWith(
      summonEffectEvent: SummonEffectEvent(
        id: state.summonEffectTick + 1,
        code: code,
        zoneKey: slotId,
        type: type,
      ),
      summonEffectTick: state.summonEffectTick + 1,
    );
  }

  void handleSet(MsgSet msg) {
    if (msg.code > 0) {
      unawaited(_cardInfo.ensureCardInfo(msg.code));
    }
    final name = _cardInfo.getCardInfo(msg.code)?.name ?? '卡片';
    _log.addLog('$name 已盖放。', player: msg.location.controller);
    // 盖放尘雾特效（背面放置不升卡图；对手盖放 code 未知为 0）。
    state = state.copyWith(
      summonEffectEvent: SummonEffectEvent(
        id: state.summonEffectTick + 1,
        code: msg.code,
        zoneKey: zoneKeyOf(
          msg.location.controller,
          msg.location.location,
          msg.location.sequence,
        ),
        type: SummonEffectType.set,
      ),
      summonEffectTick: state.summonEffectTick + 1,
    );
  }

  // ──────────────────────────────────────────
  // 攻击 / 战斗演出
  // ──────────────────────────────────────────

  void handleAttack(dynamic data) {
    final msg = data as MsgAttack;
    final from = zoneKeyOf(
      msg.attacker.controller,
      msg.attacker.location,
      msg.attacker.sequence,
    );
    final to = msg.target != null
        ? zoneKeyOf(
            msg.target!.controller,
            msg.target!.location,
            msg.target!.sequence,
          )
        : null;
    final attackerCard = ref.read(duelBoardProvider).fieldCards[from];
    final defenderCard = to == null
        ? null
        : ref.read(duelBoardProvider).fieldCards[to];
    final attackerName = _board.fieldCardName(from);
    _battlePresentationTimer?.cancel();
    state = state.copyWith(
      lastAttackFrom: from,
      lastAttackTo: to,
      attackEventId: state.attackEventId + 1,
      battlePresentation: BattlePresentation(
        attackerZoneKey: from,
        defenderZoneKey: to,
        attackerName: attackerName,
        defenderName: to == null ? null : _board.fieldCardName(to),
        // 宣言阶段即带上场上已知攻防（MSG_BATTLE 到达后以服务端数值
        // 覆盖）：信息牌不再经过「ATK ?」占位期；里侧守备攻防本身
        // 未知（null），维持 '?' 语义。
        attackerAttack: attackerCard?.attack,
        attackerDefense: attackerCard?.defense,
        attackerPosition: attackerCard?.position,
        defenderAttack: defenderCard?.attack,
        defenderDefense: defenderCard?.defense,
        defenderPosition: defenderCard?.position,
      ),
    );
    if (to != null) {
      final targetName = _board.fieldCardName(to);
      _log.addLog(
        '$attackerName 攻击 $targetName。',
        player: msg.attacker.controller,
      );
    } else {
      _log.addLog('$attackerName 发动直接攻击。', player: msg.attacker.controller);
    }
  }

  /// MSG_BATTLE 的表现部分：用服务端结算值覆盖战斗信息牌并记战报。
  ///
  /// 场上怪兽攻守写回属 board（由编排层先调 applyBattle），这里只读它。
  void applyBattlePresentation(MsgBattle msg) {
    console.log(
      'MSG_BATTLE: atk=${msg.attacker.controller}/${msg.attacker.location}/${msg.attacker.sequence} '
      'A=${msg.attackerAttack} D=${msg.attackerDefense} P=${msg.attackerPosition}; '
      'def=${msg.defender.controller}/${msg.defender.location}/${msg.defender.sequence} '
      'A=${msg.defenderAttack} D=${msg.defenderDefense} P=${msg.defenderPosition}; '
      'hasDefender=${msg.hasDefender}',
    );
    final attackerZoneKey = zoneKeyOf(
      msg.attacker.controller,
      msg.attacker.location,
      msg.attacker.sequence,
    );
    final defenderZoneKey = msg.hasDefender
        ? zoneKeyOf(
            msg.defender.controller,
            msg.defender.location,
            msg.defender.sequence,
          )
        : null;
    final base =
        state.battlePresentation ??
        BattlePresentation(
          attackerZoneKey: attackerZoneKey,
          defenderZoneKey: defenderZoneKey,
          attackerName: _board.fieldCardName(attackerZoneKey),
          defenderName: defenderZoneKey == null
              ? null
              : _board.fieldCardName(defenderZoneKey),
        );
    final presentation = base.copyWith(
      attackerZoneKey: attackerZoneKey,
      defenderZoneKey: defenderZoneKey,
      attackerName: _board.fieldCardName(attackerZoneKey),
      defenderName: defenderZoneKey == null
          ? null
          : _board.fieldCardName(defenderZoneKey),
      attackerAttack: msg.attackerAttack,
      attackerDefense: msg.attackerDefense,
      attackerPosition: msg.attackerPosition,
      defenderAttack: msg.hasDefender ? msg.defenderAttack : null,
      defenderDefense: msg.hasDefender ? msg.defenderDefense : null,
      defenderPosition: msg.hasDefender ? msg.defenderPosition : null,
    );
    state = state.copyWith(battlePresentation: presentation);
    // 攻击方归属：由攻击方槽位的控制者解析玩家名前缀。
    final attackerController = ref
        .read(duelBoardProvider)
        .fieldCards[attackerZoneKey]
        ?.controller;
    if (msg.hasDefender) {
      _log.addLog(
        '${presentation.attackerName} ${_battleValueLabel(msg.attackerAttack, msg.attackerDefense, msg.attackerPosition)} '
        'VS '
        '${presentation.defenderName} ${_battleValueLabel(msg.defenderAttack, msg.defenderDefense, msg.defenderPosition)}。',
        player: attackerController,
      );
    } else {
      _log.addLog(
        '${presentation.attackerName} 进行直接攻击结算。',
        player: attackerController,
      );
    }
  }

  String _battleValueLabel(int attack, int defense, int? position) {
    final isDefense = position != null && (position & 0x0c) != 0;
    return isDefense ? 'DEF $defense' : 'ATK $attack';
  }

  // ──────────────────────────────────────────
  // 伤害步骤 / 其它演出
  // ──────────────────────────────────────────

  void handleDamageStepStart() {
    _battlePresentationTimer?.cancel();
    state = state.copyWith(inDamageStep: true);
    _log.addLog('进入伤害步骤。');
  }

  void handleDamageStepEnd() {
    state = state.copyWith(inDamageStep: false);
    _log.addLog('伤害步骤结束。');
    scheduleBattlePresentationClear();
  }

  void handleAttackDisabled() {
    state = state.copyWith(inDamageStep: false);
    _log.addLog('此次攻击无效。');
    scheduleBattlePresentationClear(delay: const Duration(milliseconds: 600));
  }

  void handleBecomeTarget(MsgBecomeTarget msg) {
    _log.addLog('${msg.count} 张卡成为效果对象。');
  }
}
