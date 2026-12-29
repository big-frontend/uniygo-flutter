import 'dart:ui' show Offset;
import 'package:flutter/scheduler.dart';
import '../util/raycast_3d.dart' show worldToScreen;
import 'hand_deal.dart';
import 'dart:async';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/states/duel_attack_state.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/states/duel_shuffle_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:flame_3d/camera.dart';
import 'package:flutter/foundation.dart' show debugPrint, ValueNotifier;
import 'package:flame_3d/game.dart';

import '../components/camera_rig.dart';
import '../components/lp/lp_component.dart';
import '../components/hand_fan/hand_fan_component.dart';
import '../components/phase_rail/phase_rail_component.dart';
import '../components/player_status/player_status_component.dart';
import '../components/zone/zone_grid_component.dart';
import '../vfx/board_vfx_component.dart';
import '../vfx/status_vfx_component.dart';

import '../models/field_layout.dart';
import '../components/card/card_state.dart';
import 'package:biz/util/field_zone_key.dart' show zoneKeyOf;
import 'package:biz/util/idle_activation.dart';

import '../util/card_exit_map.dart';
import '../vfx/battle_vfx_component.dart';
import '../util/chain_order_map.dart';
import 'package:biz/util/chain_departure_stage.dart';

import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_HAND,
        CARD_ZONE_REMOVED,
        DuelPhase,
        CARD_ZONE_DECK,
        CARD_ZONE_EXTRA,
        CARD_ZONE_FZONE,
        CARD_ZONE_GRAVE,
        CARD_ZONE_MZONE,
        CARD_ZONE_SZONE,
        POS_FACEDOWN_ATTACK,
        POS_FACEUP_ATTACK;
import 'package:biz/duel/states/select_state.dart';

/// 场景就绪闸（纯 Dart，可单测）：onLoad 完成前快照类指令缓存
/// 最新一帧待就绪后重放；事件类 tick 特效（召唤/抽牌/LP/攻击/洗牌）
/// 直接丢弃——瞬时表现补播没有意义。
class SceneReadyGate<T> {
  bool _ready = false;
  T? _pending;

  /// 场景是否已就绪。
  bool get isReady => _ready;

  /// 快照类指令入口：已就绪返回 true（调用方直接执行）；
  /// 未就绪缓存最新一帧（覆盖旧帧）并返回 false。
  bool offerSnapshot(T snapshot) {
    if (_ready) return true;
    _pending = snapshot;
    return false;
  }

  /// 事件类指令入口：未就绪直接丢弃（返回 false）。
  bool offerEvent() => _ready;

  /// 标记就绪并取出待回放快照（可能为 null）。
  T? markReadyAndTakePending() {
    _ready = true;
    final pending = _pending;
    _pending = null;
    return pending;
  }

  /// 复位（detach 时用）。
  void reset() {
    _ready = false;
    _pending = null;
  }
}

/// 战场快照（合成视图）：board / hud / effect / chain 四份子状态。
///
/// 已禁用「整份快照」聚合 provider，播放层又确实要四份一起看（一次 diff
/// 要同时判断卡片移动、阶段、召唤 tick 与连锁），所以在 Game 侧分别订阅
/// 四个子 provider、各取一份最新值拼成这个 record 再传进来。
///
/// record 自带结构判等，而四个子状态都实现了 ==（不可变 copyWith 纪律），
/// 因此「等值新快照」不会被当成一次变化。
typedef FieldSnapshot = ({
  DuelBoardState board,
  DuelAttackState attack,
  DuelStatusState hud,
  DuelLpState lp,
  DuelShuffleState shuffle,
  CardConfirmState confirm,
  DuelChainState chain,
});

/// 状态编排 mixin：把战场快照（四份子状态的合成）的 diff / tick 事件翻译
/// 成 3D 指令。
///
/// Provider 订阅仍由 Duel3DGame（RiverpodGameMixin）负责；本 mixin 不读
/// Provider，只接收调用方传入的状态：
/// - zoneGrid → 立牌增删改
/// - summonEffectTick → 召唤特效 + 运镜 + 立牌登场
/// - drawAnimationTick → 抽牌飞牌
/// - lpChangeTick → 伤害/回复数字 + 轻晃
/// - lastAttackFrom/To → 攻击前扑 + 命中爆发 + 震屏 + 高攻光束
/// - deckShuffleTick → 洗牌粒子
/// - select/confirm 状态 → 地砖高亮（可选中/已勾选/放置目标）
mixin DuelStatePlayback on FlameGame3D<World3D, CameraComponent3D> {
  ZoneGridComponent get zoneGrid;
  BoardVfxComponent get boardVfx;
  BattleVfxComponent get battleVfx;
  LpComponent get selfLpComponent;
  LpComponent get oppoLpComponent;
  StatusVfxComponent get statusVfx;
  HandFanComponent get handFanSelf;
  HandFanComponent get handFanOpp;
  bool get screenHud;
  PhaseRailComponent get phaseRail;
  PlayerStatusComponent get selfPlate;
  PlayerStatusComponent get oppPlate;
  CameraRig get cameraRig;
  List<ZoneSlot3D> get slots;
  String get selfLabel;
  set selfLabel(String value);
  String get oppLabel;
  set oppLabel(String value);

  /// 场景装配闸（B1）：onLoad 完成前 game 的 late 字段（zoneGrid/
  /// vfx 组件）不可触碰。
  final _gate = SceneReadyGate<FieldSnapshot>();

  final _pendingDraws = <DrawAnimationEvent>[];
  final selfDeal = HandDeal();
  final opponentDeal = HandDeal();

  void advanceDeals(double dt) {
    if (!screenHud ||
        !_gate.isReady ||
        (!selfDeal.active && !opponentDeal.active)) {
      return;
    }
    for (final deal in [selfDeal, opponentDeal]) {
      if (!deal.active) continue;
      final start = _slotGroundCenter(
        deal == selfDeal ? 'self_deck' : 'opp_deck',
      );
      if (start == null || size.y <= 0 || size.x <= 0) continue;
      final pixel = worldToScreen(
        worldPoint: start,
        viewportSize: size,
        viewMatrix: camera.viewMatrix,
        projectionMatrix: camera.projectionMatrix,
      );
      if (pixel == null) continue;
      deal.deck = Offset(pixel.x, pixel.y);
      deal.advance(dt);
    }
    _notifyHandRevision();
  }

  /// 连锁离场暂存（与 room1 共用）：发动代价/被无效的卡先留在原位，
  /// 等该环成败落定并停留展示失败 BAN 后再放行到目的地。
  final ChainDepartureStage _departureStage = ChainDepartureStage();

  /// 最近一次收到的原始快照（暂存 tick 放行时用来重刷 HUD）。
  FieldSnapshot? _lastSnapshot;

  /// 当前展示棋盘（连锁暂存后；选择/判定仍用原始快照）。
  final handRevision = ValueNotifier<int>(0);
  bool _handRevisionScheduled = false;

  void _notifyHandRevision() {
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      handRevision.value++;
      return;
    }
    // GameWidget 可在 LayoutBuilder 中推进游戏，避免此时通知兄弟 HUD。
    if (_handRevisionScheduled) return;
    _handRevisionScheduled = true;
    scheduler.addPostFrameCallback((_) {
      _handRevisionScheduled = false;
      if (isMounted) handRevision.value++;
    });
  }

  ChainDepartureStage get handStage => _departureStage;
  DuelBoardState get displayBoardState => _departureStage.displayBoard;

  /// 场景就绪时由 Game 调用：回放就绪前缓存的最新快照，并补一次高亮。
  ///
  /// 状态全部由调用方传入（[FieldSnapshot] 由 Game 侧分别订阅四个子
  /// provider 后组合），bridge 自身不读 Provider。
  void onSceneReady({
    required FieldSnapshot field,
    required SelectState select,
    required Set<String> activatableZones,
    required Set<String> placeTargetFieldKeys,
    required Set<String> selectableFieldKeys,
    required Set<String> selectedFieldKeys,
    required Set<int> selectableHandSequences,
    required Set<int> selectedHandSequences,
    required CardConfirmState confirm,
  }) {
    if (_gate.isReady) return;
    final pending = _gate.markReadyAndTakePending();
    // 场景就绪时先把暂存器对齐到当前快照，后续离场判断才有基线。
    final baseline = pending ?? field;
    _departureStage.update(board: baseline.board, chain: baseline.chain);
    // 重连或观战时手牌可能已在初始快照中。首帧也要排扇面，不能等下一次抽牌。
    if (screenHud) _notifyHandRevision();
    if (screenHud) _syncHud(baseline, _departureStage.displayBoard);
    // 就绪前的快照若 board 里没有牌，**不要**拿它回放：演示页（debug）的
    // 场地是 zoneGrid 直接喂的静态卡，按空 board 回放会把它们全清掉；
    // 真实房间这份快照有牌时照常落位。
    if (pending != null) {
      // 场景就绪时场上可能已经打完半个回合：直接落位，不补播入场动画，
      // 否则会像「加载页里突然在召唤」。
      final pendingCards = _renderCards(pending.board);
      if (pendingCards.isNotEmpty) {
        zoneGrid.applySnapshot(
          pendingCards,
          animateAdded: false,
          stackCounts: _pileCounts(pending.board),
        );
      }
    }
    syncHighlights(
      field: field,
      select: select,
      activatableZones: activatableZones,
      placeTargetFieldKeys: placeTargetFieldKeys,
      selectableFieldKeys: selectableFieldKeys,
      selectedFieldKeys: selectedFieldKeys,
      selectableHandSequences: selectableHandSequences,
      selectedHandSequences: selectedHandSequences,
      confirm: confirm,
    );
    if (screenHud) {
      final board = baseline.board;
      for (final self in [true, false]) {
        final total = self ? board.selfHand.length : board.opponentHand.length;
        final pending = _pendingDraws
            .where((e) => (e.player == board.myController) == self)
            .fold<int>(0, (n, e) => n + e.codes.length);
        final opening =
            baseline.hud.turnCount <= 1 &&
            board.fieldCards.isEmpty &&
            total >= 5;
        (self ? selfDeal : opponentDeal).enqueue(
          total,
          opening ? total : pending,
        );
      }
    } else {
      for (final draw in _pendingDraws) {
        _playDraw(draw, baseline.board.myController);
      }
    }
    _pendingDraws.clear();
  }

  void resetPlayback() {
    selfDeal.reset();
    opponentDeal.reset();
    _pendingDraws.clear();
    _departureStage.reset();
    _lastSnapshot = null;
    _gate.reset();
  }

  // ───────────────────────── HUD ─────────────────────────

  /// 把快照里的手牌 / 阶段 / 双方 LP 同步到 3D HUD。
  ///
  /// 手牌用 `selfHand`（己方）与 `opponentHand.length`（对方只露卡背，卡号
  /// 无关，但数量要有）；导轨用 `phase` + `turnCount`；名牌文字是
  /// `名字 · LP 8000`，名字协议里没有，按座位固定（见 [_selfName]）。
  void _syncHud(FieldSnapshot state, DuelBoardState displayBoard) {
    final self = handFanSelf;
    final opp = handFanOpp;
    self.setCodes(displayBoard.selfHand);
    // 对方手牌仍然只画**卡背**（卡号不外显），但把真实卡号交给扇形，
    // 这样点某一张能弹检查器（观战/公开手牌场景需要）。
    opp.setCodes(displayBoard.opponentHand);

    if (screenHud) return;
    final phase = state.hud.phase == DuelPhase.idle
        ? DuelPhase.dp
        : state.hud.phase;
    phaseRail.setPhase(phase);

    // 名字取房间玩家列表：tag 模式下 playerNameOf 会按 turnCount 推导
    // 当前上场队友，正好用于「队友名牌」；房间信息缺失时退回固定文案。
    final hasPlayers = state.hud.players.isNotEmpty;
    final selfName = hasPlayers
        ? state.board.playerNameOf(
            state.board.myController,
            state.hud.players,
            turnCount: state.hud.turnCount,
          )
        : 'DUELIST';
    final oppName = hasPlayers
        ? state.board.playerNameOf(
            1 - state.board.myController,
            state.hud.players,
            turnCount: state.hud.turnCount,
          )
        : 'NEON_RIVAL';
    this
      ..selfLabel =
          '${selfName.isEmpty ? 'DUELIST' : selfName}  ·  LP ${state.lp.selfLp}'
      ..oppLabel =
          '${oppName.isEmpty ? 'NEON_RIVAL' : oppName}  ·  LP ${state.lp.opponentLp}';
  }

  // ───────────────────────── 场地快照 ─────────────────────────

  void onFieldChanged(
    FieldSnapshot? prev,
    FieldSnapshot next, {
    bool animateAdded = true,
  }) {
    // B1 闸：场景未就绪——快照缓存最新一帧（ready 后重放），
    // tick 事件特效直接丢弃。
    //
    // 例外是抽牌：开场发 5 张是进房后的第一批消息，常常比 onLoad 还早，
    // 一律丢弃的话整局看不到发牌（08 行整条动效白做）。这里把双方的
    // 抽牌事件单独留到 ready 后补播。
    if (!_gate.isReady &&
        prev != null &&
        next.board.drawAnimationTick != prev.board.drawAnimationTick) {
      final draw = next.board.drawAnimationEvent;
      if (draw != null) _pendingDraws.add(draw);
    }
    _lastSnapshot = next;
    if (!_gate.offerSnapshot(next)) return;
    // 连锁离场暂存：先按权威 board/chain 推进暂存器，再用展示棋盘渲染。
    // 权威状态本身不变（选择/应答照常用 next.board），只有视觉层被压住。
    final beforeDisplay = _departureStage.displayBoard;
    final stageUpdate = _departureStage.update(
      board: next.board,
      chain: next.chain,
    );
    if (screenHud &&
        (stageUpdate.displayChanged ||
            stageUpdate.failureChanged ||
            prev?.chain != next.chain)) {
      _notifyHandRevision();
    }
    final displayBoard = _departureStage.displayBoard;
    if (screenHud && prev != null) {
      if (next.board.drawAnimationTick < prev.board.drawAnimationTick) {
        selfDeal.reset();
        opponentDeal.reset();
      }
      if (displayBoard.selfHand.length < beforeDisplay.selfHand.length) {
        selfDeal.reset();
      }
      if (displayBoard.opponentHand.length <
          beforeDisplay.opponentHand.length) {
        opponentDeal.reset();
      }
    }
    // 本帧是否有召唤/盖放事件：有的话，这张卡的入场动画交给
    // [_playSummon]（summon/set/flip 三种不同演出），这里不能再让它走
    // 默认的 appear——两条补间同时写 card.scale 会互相覆盖，实机表现为
    // 「先缩放一下、又突然跳到另一种缩放」。
    final summoning =
        prev != null &&
        next.board.summonEffectTick != prev.board.summonEffectTick &&
        next.board.summonEffectEvent != null;
    final summonedKey = summoning
        ? next.board.summonEffectEvent!.zoneKey
        : null;
    // 立牌摆放。离场去向要先算：applySnapshot 在同一个 diff 里就要知道
    // 消失的卡是「送墓 / 回卡组 / 回额外」，否则只能落到原地倒地。
    // 渲染卡表 = board 场上卡 + 每个「有张数」的牌堆代表卡：演示页（debug）
    // 的场地由 zoneGrid 直接喂静态卡，board 恒为空；照空 board 重放会清掉
    // 演示卡，所以只有「前后都没有可渲染的卡」时才跳过——真实房间最后一张
    // 离场（有牌 → 空）仍然照常应用，不会留残影。
    final prevCards = prev == null
        ? const <String, FieldCard>{}
        : _renderCards(beforeDisplay);
    final nextCards = _renderCards(displayBoard);
    _tracePiles(displayBoard, nextCards);
    // 普通场上破坏离场：给离场补间带上破坏标记，让卡在落地前显示裂纹破坏样式。
    final normalExitMarks = <String, ChainMoveMark>{};
    final moveEvent = next.board.cardMoveEvent;
    if (prev != null &&
        next.board.cardMoveTick != prev.board.cardMoveTick &&
        moveEvent != null &&
        moveEvent.isDestroyed &&
        !moveEvent.isBattleDestroyed &&
        _usesFieldExit(moveEvent)) {
      var moveZone = moveEvent.fromLocation;
      var moveSeq = moveEvent.fromSequence;
      if ((moveZone & CARD_ZONE_FZONE) != 0) {
        moveZone = CARD_ZONE_SZONE;
        moveSeq = 5;
      }
      normalExitMarks['${moveEvent.fromController}_${moveZone}_$moveSeq'] =
          const ChainMoveMark(destroyed: true);
    }
    if (prevCards.isNotEmpty || nextCards.isNotEmpty) {
      zoneGrid.applySnapshot(
        nextCards,
        animateAdded: animateAdded,
        exits: _exitDestinations(prev, next),
        exitMarks: normalExitMarks,
        // 牌堆区张数（显式给 PileComponent，覆盖到对应 label）。
        stackCounts: _pileCounts(displayBoard),
        // 正在召唤的那张卡跳过默认入场动画（由 _playSummon 播专属演出）。
        skipEntranceFor: summonedKey == null ? const {} : {summonedKey},
      );
    }

    // 任意跨区移动的飞牌（回手/上场等）。离场三轨迹已经由
    // applySnapshot 的 exits 处理，这里跳过，避免同一张卡飞两次。
    _playCardMove(prev, next);

    // HUD：手牌 / 阶段导轨 / 名牌。全部走「内容没变就跳过」的 setter，
    // 不会因为每帧 tick 反复重烘焙纹理。
    _syncHud(next, displayBoard);

    // 召唤特效
    if (prev != null &&
        next.board.summonEffectTick != prev.board.summonEffectTick &&
        next.board.summonEffectEvent != null) {
      _playSummon(next);
    }

    // 抽牌
    if (prev != null &&
        next.board.drawAnimationTick != prev.board.drawAnimationTick &&
        next.board.drawAnimationEvent != null) {
      _playDraw(next.board.drawAnimationEvent!, next.board.myController);
    }

    // LP 变化：数字牌 + 名牌闪烁 + 震屏。
    //
    // 走 `lpChangeEvent`（带 kind：damage/recover/pay/set），而不是只看
    // delta 的正负——「支付代价」和「直接改值」以前都被当成伤害或回复，
    // 标签和配色都是错的。同侧同 kind 800ms 内的连续变动由 LpComponent
    // 合并累加（连击伤害不会飘一串数字）。
    if (prev != null &&
        next.lp.lpChangeTick != prev.lp.lpChangeTick &&
        next.lp.lpChangeEvent != null) {
      final event = next.lp.lpChangeEvent!;
      final isSelf = event.player == next.board.myController;
      final lp = isSelf ? selfLpComponent : oppoLpComponent;
      lp.show(event);
      final heal = event.kind == LpChangeKind.recover;
      if (!screenHud) (isSelf ? selfPlate : oppPlate).flash(heal: heal);
      cameraRig.shake(intensity: 0.12, duration: 0.3);
    }

    battleVfx.sync(prev?.attack, next.attack, next.board);

    // 洗牌（主卡组 / 额外卡组 / 手牌）：各自播在自己的槽位上
    // （主卡组 → self_deck，额外 → self_extra，手牌 → 扇形抖动）。
    if (prev != null &&
        next.shuffle.selfDeckShuffleTick != prev.shuffle.selfDeckShuffleTick) {
      final pile = zoneGrid.pileOf('self_deck');
      if (pile != null) unawaited(pile.playShuffle());
    }
    if (prev != null &&
        next.shuffle.oppDeckShuffleTick != prev.shuffle.oppDeckShuffleTick) {
      final pile = zoneGrid.pileOf('opp_deck');
      if (pile != null) unawaited(pile.playShuffle());
    }
    if (prev != null &&
        next.shuffle.selfExtraShuffleTick !=
            prev.shuffle.selfExtraShuffleTick) {
      final pile = zoneGrid.pileOf('self_extra');
      if (pile != null) unawaited(pile.playShuffle());
    }
    if (prev != null &&
        next.shuffle.oppExtraShuffleTick != prev.shuffle.oppExtraShuffleTick) {
      final pile = zoneGrid.pileOf('opp_extra');
      if (pile != null) unawaited(pile.playShuffle());
    }
    if (prev != null &&
        next.shuffle.handShuffleCount != prev.shuffle.handShuffleCount) {
      final isSelf = next.shuffle.handShufflePlayer == next.board.myController;
      // 手牌洗切只做扇形视觉抖动，不重排 _entries：手牌点击与
      // onCardTap(sequence, code) 都按服务端 selfHand 下标工作。
      (isSelf ? handFanSelf : handFanOpp).playShuffle();
    }

    // 卡组顶被公开（MSG_DECK_TOP）：内容与动效信号都在确认层。
    if (prev != null &&
        next.confirm.deckTopRevealTick != prev.confirm.deckTopRevealTick) {
      final player = next.confirm.deckTopRevealPlayer;
      final top = next.confirm.deckTops[player];
      // 只有真正被公开（里侧翻开展示）的顶卡才有可见动效。
      if (top != null && top.isReversed) {
        final pile = zoneGrid.pileOf(
          player == next.board.myController ? 'self_deck' : 'opp_deck',
        );
        pile?.playDeckTopFlip();
      }
    }

    // 整副卡组翻开展示（MSG_REVERSE_DECK）：两侧卡组各播一次脉冲。
    if (prev != null &&
        next.confirm.reverseDeckTick != prev.confirm.reverseDeckTick) {
      for (final label in const ['self_deck', 'opp_deck']) {
        final pile = zoneGrid.pileOf(label);
        if (pile == null) continue;
        pile.playDeckTopPulse();
        pile.playDeckTopFlip();
      }
    }

    // 盖放卡换位（MSG_SHUFFLE_SET_CARD）：被换位的卡槽逐个闪一下。
    if (prev != null &&
        next.shuffle.setCardShuffleCount != prev.shuffle.setCardShuffleCount) {
      for (final loc in [
        ...next.shuffle.setCardShuffleFrom,
        ...next.shuffle.setCardShuffleOverlay,
      ]) {
        zoneGrid.playSetCardShuffle(
          next.board.fieldCardKey(loc.controller, loc.location, loc.sequence),
        );
      }
    }

    // MSG_SWAP：场上交换（消息无负载，位置由后续 MOVE 搬）——中心闪光 + 轻震。
    if (prev != null && next.board.swapTick != prev.board.swapTick) {
      boardVfx.playFieldSwap();
      cameraRig.shake(intensity: 0.10, duration: 0.22);
    }
    // MSG_SWAP_GRAVE_DECK：墓地 → 卡组 飞一张卡背。
    if (prev != null &&
        next.board.graveDeckSwapTick != prev.board.graveDeckSwapTick) {
      _playGraveDeckSwap(
        next.board.graveDeckSwapPlayer,
        next.board.myController,
      );
    }
    // MSG_TAG_SWAP：手牌重排 + 卡组顶翻开 + 卡组槽位粒子。
    if (prev != null && next.hud.tagSwapTick != prev.hud.tagSwapTick) {
      statusVfx.playTagSwap(next.hud.tagSwapPlayer, next.board.myController);
    }
    // MSG_MATCH_KILL：对局被服务器终止——全场红光 + 强震。
    if (prev != null && next.hud.matchKillTick != prev.hud.matchKillTick) {
      statusVfx.playMatchKill();
    }
    // MSG_AI_NAME / MSG_SIBYL_NAME：只换 HUD 名牌文案，不动场地。
    if (prev != null && next.board.aiNameTick != prev.board.aiNameTick) {
      oppLabel = next.board.aiName;
    }
    if (prev != null && next.board.sibylNameTick != prev.board.sibylNameTick) {
      selfLabel = next.board.sibylSelfName;
      oppLabel = next.board.sibylOppName;
    }
  }

  /// 本次快照消失卡槽的离场去向（设计稿 `03 动效时间轴` 第 02/04/05 行）。
  ///
  /// 去向只能从 [DuelBoardState.cardMoveEvent] 拿（`fieldCards` 的 diff 只
  /// 知道「没了」）：`toLocation` 0x10=墓地 / 0x01=卡组 / 0x40=额外。
  /// 其余去向（除外 / 手牌 / 超量素材）设计稿没有专门轨迹，返回空表让
  /// 立牌退回原地倒地。
  ///
  /// 已知限制：biz 约定同帧多条移动只保留最后一条事件，所以同帧多张卡
  /// 同时离场时只有最后一张有精确轨迹。
  /// 任意卡牌移动的飞牌演出（对应 room1 DuelFieldEffectMixin 的移动回放）。
  ///
  /// room3 之前只有「消失的卡」的三种离场轨迹，回手/上场这类移动是**瞬移**，
  /// 实机看起来像 bug。这里用 [BoardVfxComponent.playCardFlight] 补一条弧线。
  void _playCardMove(FieldSnapshot? prev, FieldSnapshot next) {
    final event = next.board.cardMoveEvent;
    if (prev == null || event == null) return;
    if (next.board.cardMoveTick == prev.board.cardMoveTick) return;
    // 被连锁暂存压住的移动：此时不播，放行时由 tickChainDeparted 补播。
    if (_departureStage.takeDeferredMoveEvent(event)) return;
    // 破坏爆发：字段落轨迹与否都要播，起点用移动前棋盘（prev.board）算。
    _playDestroy(event, source: prev.board);
    if (!_usesFieldExit(event)) {
      _playFlight(
        event,
        next.board,
        source: prev.board,
        // 战斗破坏已有攻击/战斗动效，不再叠加裂纹破坏样式。
        destroyed: event.isDestroyed && !event.isBattleDestroyed,
      );
    }
  }

  /// 被破坏的场上卡在离场起点播破坏爆发；普通移动/送墓/回手等不触发。
  void _playDestroy(CardMoveEvent event, {required DuelBoardState source}) {
    if (!event.isDestroyed) return;
    final at = _moveAnchor(
      event.fromController,
      event.fromLocation,
      event.fromSequence,
      source,
    );
    if (at == null) return;
    boardVfx.playDestroyVfx(at, battle: event.isBattleDestroyed);
  }

  bool _usesFieldExit(CardMoveEvent event) =>
      !event.fromOverlay &&
      (event.fromLocation &
              (CARD_ZONE_MZONE | CARD_ZONE_SZONE | CARD_ZONE_FZONE)) !=
          0 &&
      (event.toLocation == CARD_ZONE_GRAVE ||
          event.toLocation == CARD_ZONE_DECK ||
          event.toLocation == CARD_ZONE_EXTRA);

  void _playFlight(
    CardMoveEvent event,
    DuelBoardState board, {
    required DuelBoardState source,
    ChainFailure? chainFailure,
    int? chainSequence,
    bool destroyed = false,
  }) {
    final from = _moveAnchor(
      event.fromController,
      event.fromLocation,
      event.fromSequence,
      source,
    );
    final to = _moveAnchor(
      event.toController,
      event.toLocation,
      event.toSequence,
      board,
    );
    if (from == null || to == null) return;
    boardVfx.playCardFlight(
      from: from,
      to: to,
      code: event.code,
      // 0 = 不可知（对方手牌/卡组），按卡背飞。
      faceDown: event.code <= 0,
      duration: 0.32,
      chainFailure: chainFailure,
      chainSequence: chainSequence,
      destroyed: destroyed,
    );
  }

  /// 移动端点 → 世界坐标。手牌用扇形槽位，其余用卡槽中心（含侧区）。
  Vector3? _moveAnchor(
    int controller,
    int zone,
    int sequence,
    DuelBoardState board,
  ) {
    // 场地魔法在 fieldCards 里归一化为魔陷区 5 号位（与 biz 一致）。
    var z = zone;
    var seq = sequence;
    if ((z & CARD_ZONE_FZONE) != 0) {
      z = CARD_ZONE_SZONE;
      seq = 5;
    }
    if (z == CARD_ZONE_HAND) {
      final isSelf = controller == board.myController;
      final count = isSelf ? board.selfHand.length : board.opponentHand.length;
      if (count <= 0) return null;
      return Field3DLayout.handFanTarget(
        seq.clamp(0, count - 1),
        count,
        self: isSelf,
      );
    }
    // 侧区（墓地/除外/额外/卡组）只显示最上面一张，用 seq 0 的 key。
    final key =
        z == CARD_ZONE_GRAVE ||
            z == CARD_ZONE_REMOVED ||
            z == CARD_ZONE_EXTRA ||
            z == CARD_ZONE_DECK
        ? '${controller}_${z}_0'
        : '${controller}_${z}_$seq';
    return zoneGrid.slotCardCenter(key);
  }

  String? _lastPileTrace;

  /// 牌堆渲染自检：张数或结果变化时打一行（仅 debug 构建）。
  ///
  /// 「某侧牌堆不显示」时这一行能直接区分是「board 计数为 0」还是
  /// 「计数有、渲染卡没生成」。
  void _tracePiles(DuelBoardState board, Map<String, FieldCard> cards) {
    assert(() {
      final signature =
          '${board.selfDeck}/${board.selfExtra}/${board.selfGrave}/'
          '${board.selfRemoved} vs ${board.oppDeck}/${board.oppExtra}/'
          '${board.oppGrave}/${board.oppRemoved}';
      if (signature == _lastPileTrace) return true;
      _lastPileTrace = signature;
      final piles =
          cards.keys
              .where(
                (k) =>
                    k.endsWith('_1_0') ||
                    k.endsWith('_64_0') ||
                    k.endsWith('_16_0') ||
                    k.endsWith('_32_0'),
              )
              .toList()
            ..sort();
      debugPrint('pileCards: $signature my=${board.myController} keys=$piles');
      return true;
    }());
  }

  /// 渲染用卡表：board 只有场上卡，牌堆区（卡组/额外/墓地/除外）在 board
  /// 里只有**计数**、没有卡对象。这里给每个「张数 > 0」的牌堆槽补一张代表卡
  /// （code=0、里侧），交给 PileComponent 画出叠放与右下角张数角标。
  Map<String, FieldCard> _renderCards(DuelBoardState board) {
    final cards = <String, FieldCard>{...board.fieldCards};

    /// 牌堆代表卡：三张牌堆的可见性不同——
    /// - 卡组 / 额外卡组：盖放区，只公开张数 → 卡背；
    /// - 墓地 / 除外：公开区，顶牌是明牌 → 有卡码就画卡面。
    void pile(int controller, int zone, int count, {int? faceUpCode}) {
      if (count <= 0) return;
      final key = zoneKeyOf(controller, zone, 0);
      cards.putIfAbsent(
        key,
        () => FieldCard(
          code: faceUpCode ?? 0,
          controller: controller,
          zone: zone,
          sequence: 0,
          // 牌堆是竖着的一摞：用「攻击/里侧攻击」让卡保持竖放，
          // 里侧守备会被 CardMotion 横转 90°，看着像倒着的卡。
          position: faceUpCode == null
              ? POS_FACEDOWN_ATTACK
              : POS_FACEUP_ATTACK,
        ),
      );
    }

    /// 牌堆顶牌的**可见**卡码：从后往前找最后一张已知明牌。
    ///
    /// 牌堆在场景里只是「一摞」的示意，没有真正的顶牌：只要这一摞里存在
    /// **表侧**的卡（卡码 > 0），显示它的卡面是合法信息；整摞都是里侧
    /// （0，如强欲而贪欲之壶的里侧除外）才画卡背。
    ///
    /// 不能反过来「只看最后一项」：卡码列表按 sequence 排，里侧/表侧混在
    /// 一起时最后一项可能恰好是里侧卡，于是整堆明明有明牌却只看到卡背。
    int? topFaceUpCode(List<int> codes) {
      for (final code in codes.reversed) {
        if (code > 0) return code;
      }
      return null;
    }

    final counts = _pileCounts(board);
    final my = board.myController;
    pile(my, CARD_ZONE_DECK, counts['self_deck']!);
    pile(1 - my, CARD_ZONE_DECK, counts['opp_deck']!);
    pile(
      my,
      CARD_ZONE_EXTRA,
      counts['self_extra']!,
      faceUpCode: topFaceUpCode(board.selfExtraCodes),
    );
    pile(1 - my, CARD_ZONE_EXTRA, counts['opp_extra']!);
    // 墓地 / 除外是公开区：顶牌按已知卡码画卡面（双方都能看到）。
    pile(
      my,
      CARD_ZONE_GRAVE,
      counts['self_grave']!,
      faceUpCode: topFaceUpCode(board.selfGraveCodes),
    );
    pile(
      1 - my,
      CARD_ZONE_GRAVE,
      counts['opp_grave']!,
      faceUpCode: topFaceUpCode(board.opponentGraveCodes),
    );
    pile(
      my,
      CARD_ZONE_REMOVED,
      counts['self_banish']!,
      faceUpCode: topFaceUpCode(board.selfRemovedCodes),
    );
    pile(
      1 - my,
      CARD_ZONE_REMOVED,
      counts['opp_banish']!,
      faceUpCode: topFaceUpCode(board.opponentRemovedCodes),
    );
    return cards;
  }

  /// 牌堆区张数：显式传给 applySnapshot（由 PileComponent 按 label 使用）。
  Map<String, int> _pileCounts(DuelBoardState board) {
    // 计数兜底：计数为 0 但卡码列表有内容时，以列表长度为准（隐私字段
    // 缺计数时会让整堆静默消失）。两者都为 0 才算空。
    int pick(int count, List<int> codes) => count > 0 ? count : codes.length;
    return {
      'self_deck': board.selfDeck,
      'opp_deck': board.oppDeck,
      'self_extra': pick(board.selfExtra, board.selfExtraCodes),
      'opp_extra': pick(board.oppExtra, board.opponentExtraCodes),
      'self_grave': pick(board.selfGrave, board.selfGraveCodes),
      'opp_grave': pick(board.oppGrave, board.opponentGraveCodes),
      'self_banish': pick(board.selfRemoved, board.selfRemovedCodes),
      'opp_banish': pick(board.oppRemoved, board.opponentRemovedCodes),
    };
  }

  Map<String, CardExit> _exitDestinations(
    FieldSnapshot? prev,
    FieldSnapshot next,
  ) {
    if (prev == null) return const {};
    // 同帧只剩最后一条移动事件；其余离场的卡（Link 素材）由纯函数
    // 按墓地 / 额外卡组新增的卡码补齐，见 [exitDestinationsOf]。
    return exitDestinationsOf(prev.board, next.board);
  }

  /// 抽牌飞牌（设计稿 03 行「A→B 入手」/ 08 行「开场 5 张」）。
  ///
  /// 多张连抽（[DrawAnimationEvent.codes] 长度 ≥ 5，即开场发牌）按 08 行
  /// 规格：每张 400ms、阶梯 80ms，落点是手牌扇形的第 i 个槽位
  /// （[Field3DLayout.handFanTarget]）。单张抽牌走 03 行的 320ms、
  /// 落在扇形中心。
  void _playDraw(DrawAnimationEvent event, int myController) {
    final isSelf = event.player == myController;
    if (screenHud) {
      final hand = isSelf
          ? displayBoardState.selfHand
          : displayBoardState.opponentHand;
      (isSelf ? selfDeal : opponentDeal).enqueue(
        hand.length,
        event.codes.length,
      );
      _notifyHandRevision();
      return;
    }
    final deckCenter = _slotGroundCenter(isSelf ? 'self_deck' : 'opp_deck');
    if (deckCenter == null) return;
    final count = event.codes.length;
    final opening = count >= 5;
    // 手牌内容随 MSG_DRAW 立刻进了 board，飞牌还在空中：先把落点槽位藏
    // 起来，飞到再揭示，否则扇形里先冒一张、空中再飞一张，像抽了两张。
    final fan = isSelf ? handFanSelf : handFanOpp;
    final start = fan.codes.length - count;
    final startIndex = start < 0 ? 0 : start;
    fan.conceal([for (var i = 0; i < count; i++) startIndex + i]);
    // 兜底：飞牌事件被合并/丢弃时（历史上踩过）不能让手牌永久隐形。
    unawaited(
      Future<void>.delayed(const Duration(seconds: 3)).then((_) {
        if (_gate.isReady) fan.revealAllConcealed();
      }),
    );
    for (var i = 0; i < count; i++) {
      // 己方抽牌（含明牌）展示卡图；对方抽牌只见卡背（隐私）
      final code = event.codes[i];
      final faceCode = (isSelf || event.revealCard) && code > 0 ? code : null;
      boardVfx.playDrawFlight(
        deckCenter,
        toSelf: isSelf,
        index: i,
        faceCode: faceCode,
        duration: opening ? 0.4 : 0.32,
        // 落点按整手牌张数计算（而不是只按本次抽牌张数），否则中途抽 1 张
        // 会飞到扇形中心而不是末尾槽位，多张连抽也会和目标卡位错开。
        targetOverride: Field3DLayout.handFanTarget(
          startIndex + i,
          fan.codes.length,
          self: isSelf,
        ),
        onArrived: () => fan.reveal(startIndex + i),
      );
    }
  }

  void _playSummon(FieldSnapshot state) {
    final event = state.board.summonEffectEvent!;
    final vfx = event.type;
    final ground = zoneGrid.slotGroundCenter(event.zoneKey);
    if (ground != null) {
      boardVfx.playSummonVfx(ground, vfx);
    }
    // 立牌登场动画（快照已插入该卡，升级为对应入场）。
    // 穷举 enum switch：枚举重命名/新增值时编译期报错，不再静默落到默认。
    final card = zoneGrid.at(event.zoneKey);
    if (card != null) {
      final entrance = switch (event.type) {
        SummonEffectType.flip => CardEntrance.flip,
        SummonEffectType.set => CardEntrance.set,
        SummonEffectType.normal ||
        SummonEffectType.special ||
        SummonEffectType.ritual ||
        SummonEffectType.fusion ||
        SummonEffectType.synchro ||
        SummonEffectType.xyz ||
        SummonEffectType.link => CardEntrance.summon,
      };
      zoneGrid.playEntrance(event.zoneKey, entrance);
    }
  }

  /// 墓地 ↔ 卡组（MSG_SWAP_GRAVE_DECK）：一张卡背从墓地飞回卡组。
  void _playGraveDeckSwap(int player, int myController) {
    final self = player == myController;
    final grave = _slotGroundCenter(self ? 'self_grave' : 'opp_grave');
    final deck = _slotGroundCenter(self ? 'self_deck' : 'opp_deck');
    if (grave == null || deck == null) return;
    boardVfx.playCardFlight(
      from: grave + Vector3(0, 0.06, 0),
      to: deck + Vector3(0, 0.06, 0),
      faceDown: true,
      duration: 0.34,
    );
  }

  Vector3? _slotGroundCenter(String slotLabel) {
    for (final slot in slots) {
      if (slot.label == slotLabel) return slot.center;
    }
    return null;
  }

  // ───────────────────────── 高亮同步 ─────────────────────────

  /// 推进连锁离场暂存：失败 BAN 停留计时、到期放行到目的地并补播动画。
  ///
  /// 返回 true 表示需要重刷高亮（sticky 失败标记变化或展示卡表变化）。
  bool tickChainDeparted(double dt) {
    if (dt <= 0) return false;
    final source = _departureStage.displayBoard;
    final result = _departureStage.tick(dt);
    if (screenHud && (result.displayChanged || result.failureChanged)) {
      _notifyHandRevision();
    }
    final released = _departureStage.takeReleasedMoves();
    if (!result.displayChanged && !result.failureChanged && released.isEmpty) {
      return false;
    }
    if (_gate.isReady && (result.displayChanged || released.isNotEmpty)) {
      final board = _departureStage.displayBoard;
      final cards = _renderCards(board);
      // 离场去向按本次放行的移动事件生成（卡已从展示棋盘消失，
      // applySnapshot 据此播送墓/回卡组/回额外轨迹）。
      final exits = <String, CardExit>{};
      for (final event in released) {
        if (!_usesFieldExit(event)) continue;
        final exit = switch (event.toLocation) {
          CARD_ZONE_GRAVE => CardExit.grave,
          CARD_ZONE_DECK => CardExit.deck,
          CARD_ZONE_EXTRA => CardExit.extra,
          _ => null,
        };
        if (exit == null) continue;
        var zone = event.fromLocation;
        var sequence = event.fromSequence;
        if ((zone & CARD_ZONE_FZONE) != 0) {
          zone = CARD_ZONE_SZONE;
          sequence = 5;
        }
        exits['${event.fromController}_${zone}_$sequence'] = exit;
      }
      final exitMarks = <String, ChainMoveMark>{};
      for (final key in exits.keys) {
        final mark = _departureStage.releasedFieldMarkFor(key);
        if (mark != null) exitMarks[key] = mark;
      }
      zoneGrid.applySnapshot(
        cards,
        animateAdded: false,
        exits: exits,
        exitMarks: exitMarks,
        stackCounts: _pileCounts(board),
      );
      final snapshot = _lastSnapshot;
      if (snapshot != null) _syncHud(snapshot, board);
      for (final event in released) {
        final mark = _departureStage.takeReleasedMark(event.id);
        // 连锁暂存放行的破坏事件在这里补播一次破坏爆发（_playCardMove 已跳过）；
        // 已被无效的连锁卡已有 BAN + 连锁序号提醒，不再叠加破坏爆发。
        if (mark?.failure == null) _playDestroy(event, source: source);
        // 手牌与牌堆没有场上离场轨迹，按放行前的位置补播飞牌（保留 BAN+序号）。
        if (!_usesFieldExit(event)) {
          _playFlight(
            event,
            board,
            source: source,
            chainFailure: mark?.failure,
            chainSequence: mark?.sequence,
            destroyed: mark?.destroyed ?? false,
          );
        }
      }
    }
    return result.displayChanged ||
        result.failureChanged ||
        released.isNotEmpty;
  }

  void syncHighlights({
    required FieldSnapshot field,
    required SelectState select,
    required Set<String> activatableZones,
    required Set<String> placeTargetFieldKeys,
    required Set<String> selectableFieldKeys,
    required Set<String> selectedFieldKeys,
    required Set<int> selectableHandSequences,
    required Set<int> selectedHandSequences,
    required CardConfirmState confirm,
  }) {
    // B1 闸：zoneGrid 未装配时丢弃高亮同步
    // （就绪后的快照回放会补一次全量同步）。
    if (!_gate.offerEvent()) return;

    final choosing =
        selectableFieldKeys.isNotEmpty || selectableHandSequences.isNotEmpty;
    handFanSelf.dimUnselectable(selectableHandSequences, active: choosing);
    final selectable = selectableFieldKeys;
    final checked = selectedFieldKeys;
    final placeTargets = placeTargetFieldKeys;
    final confirmed = confirm.confirmedFieldSlotKeys;

    // 高亮按优先级叠一张表（后面的覆盖前面的），再整体求差应用：只写变化项，
    // 否则「先全清再写回」会把没变的高亮脉冲相位归零，整片场地看起来在闪。
    final highlights = <String, SlotHighlight>{
      for (final key in placeTargets) key: SlotHighlight.placeTarget,
      for (final key in selectable) key: SlotHighlight.selectable,
      for (final key in checked) key: SlotHighlight.checked,
      for (final key in confirmed) key: SlotHighlight.checked,
    };
    zoneGrid.applyHighlights(highlights);

    // 手牌上扬：可选中 / 已勾选 / 单选高亮三种态都让卡微微抬起
    // （设计稿《03 动效时间轴》第 09 行，与地砖/立牌高亮同一时机）。
    final handPrompts = {...selectableHandSequences, ...selectedHandSequences};
    handFanSelf.setSelection(handPrompts);
    // 手牌可点同样要描边：就地选择的候选常常全在手牌里，只靠「微微抬起」
    // 在俯视机位下看不出来（玩家会以为没有提示）。
    handFanSelf
      ..setSelectable(selectableHandSequences)
      ..setSelected(selectedHandSequences);

    // 场上卡描边 / 连锁角标 / 红点提醒
    //
    // 三个态各自独立，全部由这里算好后写给组件层（CardComponent 只负责画）：
    // - 描边：可选中或已勾选
    // - 左上角 CLn：该卡在连锁链上的位置（field.chain.chains 的下标 + 1）
    // - 右上角红点：当前窗口这张卡有「发动效果」动作可选
    // 连锁序号：场上卡槽 / 手牌下标 / 区域堆 label 三套映射各取所需。
    // 手牌与牌堆的角标此前缺失——玩家在墓地发动的卡看不到 CL，
    // 手上发动时卡片也没有角标（room1 的 hand.dart 一直有）。
    final chains = _departureStage.displayChains;
    final chainByZone = chainOrderByZoneKey(chains);
    final chainSelfHand = chainOrderByHandSequence(
      chains,
      controller: field.board.myController,
      myController: field.board.myController,
    );
    final chainOppHand = chainOrderByHandSequence(
      chains,
      controller: 1 - field.board.myController,
      myController: field.board.myController,
    );
    final chainByPile = chainOrderByPileLabel(
      chains,
      myController: field.board.myController,
    );
    // 失败标记走暂存器的 sticky 映射（与 room1 同源）：CHAIN_END
    // 后还要停留一段时间，期间即使链已清空也要继续画 BAN。
    final failures = _departureStage.failureMaps(field.board.myController);
    final failureByZone = failures.field;
    final failureByPile = failures.field;
    final failureSelfHand = failures.selfHand;
    final failureOppHand = failures.oppHand;
    handFanSelf.setChainOrders(chainSelfHand, failure: failureSelfHand);
    handFanOpp.setChainOrders(chainOppHand, failure: failureOppHand);
    // 公开的卡组顶（MSG_DECK_TOP + REVERSE_DECK 语义）：只有 isReversed 才画。
    // 这份披露状态归确认层（cardConfirmProvider），不再由 board 持有。
    final myController = field.board.myController;
    zoneGrid
        .pileOf('self_deck')
        ?.setDeckTop(field.confirm.deckTops[myController]);
    zoneGrid
        .pileOf('opp_deck')
        ?.setDeckTop(field.confirm.deckTops[1 - myController]);
    // 牌堆按整个区域归并。业务侧的 removed 在 3D 场地中叫 banish。
    final activatable = select.hasIdleCommand
        ? activatableFieldKeys(select)
        : <String>{};
    for (final pile in zoneGrid.piles) {
      final label = pile.slot.label;
      final zone = label.replaceFirst('_banish', '_removed');
      pile.setChainSequence(chainByPile[label], failure: failureByPile[zone]);
      pile.setAlert(activatableZones.contains(zone));
    }
    // 按「场地上实际存在的卡」遍历，而不是 board 的卡表：演示页（debug）
    // 的卡不在 board 里，按 board 遍历会让 CL 角标 / 描边 / 红点静默不生效。
    for (final key in zoneGrid.occupiedKeys) {
      if (zoneGrid.at(key) == null) continue;
      final isSelected = checked.contains(key) || confirmed.contains(key);
      final isSelectable = selectable.contains(key);
      zoneGrid.at(key)?.dimmed = choosing && !isSelectable && !isSelected;
      zoneGrid
        ..setSelectable(key, isSelectable)
        ..setSelected(key, isSelected);
      // 不用顶卡的 sequence 覆盖整堆的连锁序号和提醒。
      if (!zoneGrid.isPileKey(key)) {
        zoneGrid
          ..setChainSequence(key, chainByZone[key], failure: failureByZone[key])
          ..setAlert(key, activatable.contains(key));
      }
    }
  }
}
