import 'dart:async';
import 'dart:ui' as ui;

import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/duel_effect_state.dart';
import 'package:biz/duel/states/duel_hud_state.dart';
import 'package:biz/util/field_zone_key.dart';
import 'package:biz/duel/states/duel_hud_state.dart' show LpChangeKind;
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';

import '../components/camera_rig.dart';
import '../components/hand_fan/hand_fan_component.dart';
import '../components/phase_rail/phase_rail_component.dart';
import '../components/player_status/player_status_component.dart';
import '../components/zone/zone_grid_component.dart';
import '../fx/battle_panel_component.dart';
import '../fx/effects_manager.dart';

import '../models/camera_shot.dart';
import '../models/field_layout.dart';
import '../components/card/card_state.dart';
import '../util/chain_order_map.dart';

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
        CARD_ZONE_SZONE;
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
  DuelHudState hud,
  DuelEffectState effect,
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
  EffectsManager get effects;
  HandFanComponent get handFanSelf;
  HandFanComponent get handFanOpp;
  PhaseRailComponent get phaseRail;
  BattlePanelComponent get battlePanel;
  PlayerStatusComponent get selfPlate;
  PlayerStatusComponent get oppPlate;
  CameraRig get cameraRig;
  List<ZoneSlot3D> get slots;
  String get selfLabel;
  set selfLabel(String value);
  String get oppLabel;
  set oppLabel(String value);

  /// 场景装配闸（B1）：onLoad 完成前 game 的 late 字段（zoneGrid/
  /// effects）不可触碰。
  final _gate = SceneReadyGate<FieldSnapshot>();

  /// 场景就绪前到达的抽牌事件（开场 5 张），ready 后补播一次。
  DrawAnimationEvent? _pendingDraw;
  int? _pendingDrawController;

  /// 场景就绪时由 Game 调用：回放就绪前缓存的最新快照，并补一次高亮。
  ///
  /// 状态全部由调用方传入（[FieldSnapshot] 由 Game 侧分别订阅四个子
  /// provider 后组合），bridge 自身不读 Provider。
  void onSceneReady({
    required FieldSnapshot field,
    required SelectState select,
    required Set<String> placeTargetFieldKeys,
    required Set<String> selectableFieldKeys,
    required Set<String> selectedFieldKeys,
    required Set<int> selectableHandSequences,
    required Set<int> selectedHandSequences,
    required CardConfirmState confirm,
  }) {
    if (_gate.isReady) return;
    final pending = _gate.markReadyAndTakePending();
    if (pending != null) {
      // 场景就绪时场上可能已经打完半个回合：直接落位，不补播入场动画，
      // 否则会像「加载页里突然在召唤」。
      zoneGrid.applySnapshot(pending.board.fieldCards, animateAdded: false);
    }
    syncHighlights(
      field: field,
      select: select,
      placeTargetFieldKeys: placeTargetFieldKeys,
      selectableFieldKeys: selectableFieldKeys,
      selectedFieldKeys: selectedFieldKeys,
      selectableHandSequences: selectableHandSequences,
      selectedHandSequences: selectedHandSequences,
      confirm: confirm,
    );
    // 就绪前丢弃的抽牌补播（见 onFieldChanged 的闸注释）。
    final pendingDraw = _pendingDraw;
    final pendingController = _pendingDrawController;
    _pendingDraw = null;
    _pendingDrawController = null;
    if (pendingDraw != null && pendingController != null) {
      _playDraw(pendingDraw, pendingController);
    }
  }

  void resetPlayback() {
    _pendingDraw = null;
    _pendingDrawController = null;
    _gate.reset();
  }

  // ───────────────────────── HUD ─────────────────────────

  /// 把快照里的手牌 / 阶段 / 双方 LP 同步到 3D HUD。
  ///
  /// 手牌用 `selfHand`（己方）与 `opponentHand.length`（对方只露卡背，卡号
  /// 无关，但数量要有）；导轨用 `phase` + `turnCount`；名牌文字是
  /// `名字 · LP 8000`，名字协议里没有，按座位固定（见 [_selfName]）。
  void _syncHud(FieldSnapshot state) {
    final self = handFanSelf;
    final opp = handFanOpp;
    self.setCodes(state.board.selfHand);
    // 对方手牌仍然只画**卡背**（卡号不外显），但把真实卡号交给扇形，
    // 这样点某一张能弹检查器（观战/公开手牌场景需要）。
    opp.setCodes(state.board.opponentHand);

    final phase = state.hud.phase == DuelPhase.idle ? DuelPhase.dp : state.hud.phase;
    final turn = state.hud.turnCount <= 0 ? 1 : state.hud.turnCount;
    final selfTurn = _isSelfTurn(state);
    phaseRail..setPhase(phase);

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
          '${selfName.isEmpty ? 'DUELIST' : selfName}  ·  LP ${state.hud.selfLp}'
      ..oppLabel =
          '${oppName.isEmpty ? 'NEON_RIVAL' : oppName}  ·  LP ${state.hud.opponentLp}';
  }

  /// 当前是否己方行动：`turnCount` 为奇数时先手方行动，先手方由
  /// `myController` 判定（先手 = controller 0 那一侧）。
  bool _isSelfTurn(FieldSnapshot state) {
    final firstIsSelf = state.board.myController == 0;
    final odd = state.hud.turnCount.isOdd;
    return firstIsSelf == odd;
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
    // 一律丢弃的话整局看不到发牌（08 行整条动效白做）。这里把最新一次
    // 抽牌事件单独留到 ready 后补播。
    if (!_gate.isReady &&
        prev != null &&
        next.effect.drawAnimationTick != prev.effect.drawAnimationTick) {
      _pendingDraw = next.effect.drawAnimationEvent;
      _pendingDrawController = next.board.myController;
    }
    if (!_gate.offerSnapshot(next)) return;
    // 本帧是否有召唤/盖放事件：有的话，这张卡的入场动画交给
    // [_playSummon]（summon/set/flip 三种不同演出），这里不能再让它走
    // 默认的 appear——两条补间同时写 card.scale 会互相覆盖，实机表现为
    // 「先缩放一下、又突然跳到另一种缩放」。
    final summoning =
        prev != null &&
        next.effect.summonEffectTick != prev.effect.summonEffectTick &&
        next.effect.summonEffectEvent != null;
    final summonedKey = summoning ? next.effect.summonEffectEvent!.zoneKey : null;
    // 立牌摆放。离场去向要先算：applySnapshot 在同一个 diff 里就要知道
    // 消失的卡是「送墓 / 回卡组 / 回额外」，否则只能落到原地倒地。
    zoneGrid.applySnapshot(
      next.board.fieldCards,
      animateAdded: animateAdded,
      exits: _exitDestinations(prev, next),
      // 正在召唤的那张卡跳过默认入场动画（由 _playSummon 播专属演出）。
      skipEntranceFor: summonedKey == null ? const {} : {summonedKey},
    );

    // 任意跨区移动的飞牌（回手/上场等）。离场三轨迹已经由
    // applySnapshot 的 exits 处理，这里跳过，避免同一张卡飞两次。
    _playCardMove(prev, next);

    // HUD：手牌 / 阶段导轨 / 名牌。全部走「内容没变就跳过」的 setter，
    // 不会因为每帧 tick 反复重烘焙纹理。
    _syncHud(next);

    // 召唤特效
    if (prev != null &&
        next.effect.summonEffectTick != prev.effect.summonEffectTick &&
        next.effect.summonEffectEvent != null) {
      _playSummon(next);
    }

    // 抽牌
    if (prev != null &&
        next.effect.drawAnimationTick != prev.effect.drawAnimationTick &&
        next.effect.drawAnimationEvent != null) {
      _playDraw(next.effect.drawAnimationEvent!, next.board.myController);
    }

    // LP 变化：数字牌 + 名牌闪烁 + 震屏。
    //
    // 走 `lpChangeEvent`（带 kind：damage/recover/pay/set），而不是只看
    // delta 的正负——「支付代价」和「直接改值」以前都被当成伤害或回复，
    // 标签和配色都是错的。同侧同 kind 800ms 内的连续变动由 LpToastFeed
    // 合并累加（连击伤害不会飘一串数字）。
    if (prev != null &&
        next.hud.lpChangeTick != prev.hud.lpChangeTick &&
        next.hud.lpChangeEvent != null) {
      final event = next.hud.lpChangeEvent!;
      effects.showLpChange(event);
      final heal = event.kind == LpChangeKind.recover;
      if (event.player == next.board.myController) {
        selfPlate.flash(heal: heal);
      } else {
        oppPlate.flash(heal: heal);
      }
      cameraRig.shake(intensity: 0.12, duration: 0.3);
    }

    // 攻击宣言：按 attackEventId（单调递增）diff——字符串 key diff
    // 会吞掉「同攻击方+同目标」的连续攻击（biz 900ms 清理窗口期内
    // 第二次 MSG_ATTACK 无 diff）。
    if (prev != null &&
        next.effect.attackEventId != prev.effect.attackEventId &&
        next.effect.lastAttackFrom != null) {
      _playAttack(next);
    }

    // 洗牌（主卡组/额外/手牌，表现一致：对应侧卡组槽位粒子爆发；
    // 3D 场地无手牌槽位，手牌洗牌锚到同侧卡组位）。
    if (prev != null && next.effect.selfDeckShuffleTick != prev.effect.selfDeckShuffleTick) {
      _playShuffle('self_deck');
    }
    if (prev != null && next.effect.oppDeckShuffleTick != prev.effect.oppDeckShuffleTick) {
      _playShuffle('opp_deck');
    }
    if (prev != null &&
        next.effect.selfExtraShuffleTick != prev.effect.selfExtraShuffleTick) {
      _playShuffle('self_deck');
    }
    if (prev != null && next.effect.oppExtraShuffleTick != prev.effect.oppExtraShuffleTick) {
      _playShuffle('opp_deck');
    }
    if (prev != null && next.effect.handShuffleTick != prev.effect.handShuffleTick) {
      final isSelf = next.effect.handShufflePlayer == next.board.myController;
      // 手牌洗切只做扇形视觉抖动，不重排 _entries：手牌点击与
      // onCardTap(sequence, code) 都按服务端 selfHand 下标工作。
      (isSelf ? handFanSelf : handFanOpp).playShuffle();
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
  /// 任意卡牌移动的飞牌演出（room1 的 CardMoveAnimator 语义）。
  ///
  /// room3 之前只有「消失的卡」的三种离场轨迹，回手/上场这类移动是**瞬移**，
  /// 实机看起来像 bug。这里用 [EffectsManager.playCardFlight] 补一条弧线。
  void _playCardMove(FieldSnapshot? prev, FieldSnapshot next) {
    final event = next.board.cardMoveEvent;
    if (prev == null || event == null) return;
    if (next.board.cardMoveTick == prev.board.cardMoveTick) return;
    // 送墓 / 回卡组 / 回额外 由 applySnapshot 的离场轨迹负责。
    if (event.toLocation == CARD_ZONE_GRAVE ||
        event.toLocation == CARD_ZONE_DECK ||
        event.toLocation == CARD_ZONE_EXTRA) {
      return;
    }
    final from = _moveAnchor(
      event.fromController,
      event.fromLocation,
      event.fromSequence,
      next,
    );
    final to = _moveAnchor(
      event.toController,
      event.toLocation,
      event.toSequence,
      next,
    );
    if (from == null || to == null) return;
    effects.playCardFlight(
      from: from,
      to: to,
      code: event.code,
      // 0 = 不可知（对方手牌/卡组），按卡背飞。
      faceDown: event.code <= 0,
      duration: 0.32,
    );
  }

  /// 移动端点 → 世界坐标。手牌用扇形槽位，其余用卡槽中心（含侧区）。
  Vector3? _moveAnchor(
    int controller,
    int zone,
    int sequence,
    FieldSnapshot state,
  ) {
    // 场地魔法在 fieldCards 里归一化为魔陷区 5 号位（与 biz 一致）。
    var z = zone;
    var seq = sequence;
    if ((z & CARD_ZONE_FZONE) != 0) {
      z = CARD_ZONE_SZONE;
      seq = 5;
    }
    if (z == CARD_ZONE_HAND) {
      final isSelf = controller == state.board.myController;
      final count = isSelf ? state.board.selfHand.length : state.board.opponentHand.length;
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

  Map<String, CardExit> _exitDestinations(
    FieldSnapshot? prev,
    FieldSnapshot next,
  ) {
    final event = next.board.cardMoveEvent;
    if (prev == null || event == null) return const {};
    if (next.board.cardMoveTick == prev.board.cardMoveTick) return const {};

    final CardExit exit;
    if (event.toLocation == CARD_ZONE_GRAVE) {
      exit = CardExit.grave;
    } else if (event.toLocation == CARD_ZONE_DECK) {
      exit = CardExit.deck;
    } else if (event.toLocation == CARD_ZONE_EXTRA) {
      exit = CardExit.extra;
    } else {
      return const {};
    }

    // 场地魔法（FZONE 0x100）在 fieldCards 里归一化为魔陷区 5 号位，
    // 与 biz 的 _normalizeFieldZone 保持一致，否则 from key 对不上。
    var zone = event.fromLocation;
    var sequence = event.fromSequence;
    if ((zone & CARD_ZONE_FZONE) != 0) {
      zone = CARD_ZONE_SZONE;
      sequence = 5;
    }
    return {'${event.fromController}_${zone}_$sequence': exit};
  }

  /// 抽牌飞牌（设计稿 03 行「A→B 入手」/ 08 行「开场 5 张」）。
  ///
  /// 多张连抽（[DrawAnimationEvent.codes] 长度 ≥ 5，即开场发牌）按 08 行
  /// 规格：每张 400ms、阶梯 80ms，落点是手牌扇形的第 i 个槽位
  /// （[Field3DLayout.handFanTarget]）。单张抽牌走 03 行的 320ms、
  /// 落在扇形中心。
  void _playDraw(DrawAnimationEvent event, int myController) {
    final isSelf = event.player == myController;
    final deckCenter = _slotGroundCenter(isSelf ? 'self_deck' : 'opp_deck');
    if (deckCenter == null) return;
    final count = event.codes.length;
    final opening = count >= 5;
    for (var i = 0; i < count; i++) {
      // 己方抽牌（含明牌）展示卡图；对方抽牌只见卡背（隐私）
      final code = event.codes[i];
      final faceCode = (isSelf || event.revealCard) && code > 0 ? code : null;
      effects.playDrawFlight(
        deckCenter,
        toSelf: isSelf,
        index: i,
        faceCode: faceCode,
        duration: opening ? 0.4 : 0.32,
        targetOverride: Field3DLayout.handFanTarget(i, count, self: isSelf),
      );
    }
  }

  void _playSummon(FieldSnapshot state) {
    final event = state.effect.summonEffectEvent!;
    final fx = event.type;
    final ground = zoneGrid.slotGroundCenter(event.zoneKey);
    if (ground != null) {
      effects.playSummonFx(ground, fx);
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
    // 运镜：推近特写后回默认位
    if (ground != null) {
      cameraRig.flyTo(
        CameraShot(
          // 新机位离场地前缘很近（z≈3.9），特写只能抬高、不能后撤。
          position: Vector3(ground.x * 0.5, 3.6, ground.z + 1.6),
          target: Vector3(ground.x, 0.5, ground.z),
          duration: 0.5,
        ),
      );
      cameraRig.enqueue(
        CameraShot(
          position: Field3DLayout.defaultCameraPosition.clone(),
          target: Field3DLayout.defaultCameraTarget.clone(),
          duration: 0.8,
        ),
      );
    }
  }

  void _playAttack(FieldSnapshot state) {
    final fromKey = state.effect.lastAttackFrom!;
    final toKey = state.effect.lastAttackTo;
    if (zoneGrid.at(fromKey) == null) return;
    // 冲刺起点要在 lunge 之前定格：lunge 会持续改卡的位置，
    // 命中回调里读到的已经是扑到一半的位置，算不出被打方的滑退方向。
    final attackerOrigin = zoneGrid.slotCardCenter(fromKey);
    final targetPos = toKey != null
        ? zoneGrid.slotCardCenter(toKey)
        : null;
    // 直接攻击时冲向对方牌手锚点（新机位下 -3.4 会落到画面外，收到 -2.4）
    final impactPos = targetPos ?? Vector3(0, 0.8, -2.4);
    // 卡牌平铺后卡心离地只有 0.03：命中特效/光束要抬到卡面上方，
    // 否则半张闪光片和整根光束都会被地砖切掉一半。
    final fxPos = impactPos + Vector3(0, 0.10, 0);
    // 战斗信息牌：攻守双方的名字 + ATK/DEF（直接攻击只弹攻方一块）。
    // 锚点用卡位中心，牌面自己再抬高 0.7；缺锚点时跳过，不影响其它演出。
    final battle = state.effect.battlePresentation;
    final attackAnchor = zoneGrid.slotCardCenter(fromKey);
    if (battle != null && attackAnchor != null) {
      battlePanel.show(
        battle,
        attackerAnchor: attackAnchor,
        defenderAnchor: toKey == null
            ? null
            : zoneGrid.slotCardCenter(toKey),
      );
    }
    zoneGrid.lunge(
      fromKey,
      impactPos,
      onImpact: () {
        // 被打方沿「攻击者 → 目标」方向滑退 220ms（设计稿第 07 行
        // 「冲刺 180 + 命中 220」）。目标为空 = 直接攻击，没有立牌可推。
        if (toKey != null && attackerOrigin != null) {
          zoneGrid.shove(toKey, impactPos - attackerOrigin);
        }
        effects.playImpactFx(fxPos);
        cameraRig.shake(intensity: 0.22, duration: 0.4);
      },
    );
    // 高攻怪追加光束
    final atkValue = state.board.fieldCards[fromKey]?.attack ?? 0;
    if (atkValue >= 2000) {
      final from = zoneGrid.slotCardCenter(fromKey);
      if (from != null) {
        effects.playBeamFx(from + Vector3(0, 0.10, 0), fxPos);
      }
    }
  }

  void _playShuffle(String deckLabel) {
    final center = _slotGroundCenter(deckLabel);
    if (center == null) return;
    // 09 行「切洗」：卡堆抖动 280ms + 粒子爆发两条独立时间轴同时跑。
    unawaited(effects.playDeckShuffle(center));
    effects.particles.burst(
      origin: center + Vector3(0, 0.2, 0),
      color: const ui.Color(0xFF9FE8FF),
      count: 14,
      speed: 1.6,
      life: 0.6,
    );
  }

  Vector3? _slotGroundCenter(String slotLabel) {
    for (final slot in slots) {
      if (slot.label == slotLabel) return slot.center;
    }
    return null;
  }

  // ───────────────────────── 高亮同步 ─────────────────────────

  void syncHighlights({
    required FieldSnapshot field,
    required SelectState select,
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

    zoneGrid.clearHighlights();

    final selectable = selectableFieldKeys;
    final checked = selectedFieldKeys;
    final placeTargets = placeTargetFieldKeys;
    final confirmed = confirm.confirmedFieldSlotKeys;

    for (final key in placeTargets) {
      zoneGrid.setSlotHighlight(key, SlotHighlight.placeTarget);
    }
    for (final key in selectable) {
      zoneGrid.setSlotHighlight(key, SlotHighlight.selectable);
    }
    for (final key in checked) {
      zoneGrid.setSlotHighlight(key, SlotHighlight.checked);
    }
    for (final key in confirmed) {
      zoneGrid.setSlotHighlight(key, SlotHighlight.checked);
    }

    // 手牌上扬：可选中 / 已勾选 / 单选高亮三种态都让卡微微抬起
    // （设计稿《03 动效时间轴》第 09 行，与地砖/立牌高亮同一时机）。
    handFanSelf.setSelection({
      ...selectableHandSequences,
      ...selectedHandSequences,
    });

    // 场上卡描边 / 连锁角标 / 红点提醒
    //
    // 三个态各自独立，全部由这里算好后写给组件层（CardComponent 只负责画）：
    // - 描边：可选中或已勾选
    // - 左上角 CLn：该卡在连锁链上的位置（field.chain.chains 的下标 + 1）
    // - 右上角红点：当前窗口这张卡有「发动效果」动作可选
    // 连锁序号：场上卡槽 / 手牌下标 / 区域堆 label 三套映射各取所需。
    // 手牌与牌堆的角标此前缺失——玩家在墓地发动的卡看不到 CL，
    // 手上发动时卡片也没有角标（room1 的 hand.dart 一直有）。
    final chainByZone = chainOrderByZoneKey(field.chain.chains);
    final chainSelfHand = chainOrderByHandSequence(
      field.chain.chains,
      controller: field.board.myController,
      myController: field.board.myController,
    );
    final chainOppHand = chainOrderByHandSequence(
      field.chain.chains,
      controller: 1 - field.board.myController,
      myController: field.board.myController,
    );
    final chainByPile = chainOrderByPileLabel(
      field.chain.chains,
      myController: field.board.myController,
    );
    final negatedByZone = chainNegatedByZoneKey(field.chain.chains);
    final negatedByPile = chainNegatedByPileLabel(
      field.chain.chains,
      myController: field.board.myController,
    );
    final negatedSelfHand = chainNegatedByHandSequence(
      field.chain.chains,
      controller: field.board.myController,
      myController: field.board.myController,
    );
    final negatedOppHand = chainNegatedByHandSequence(
      field.chain.chains,
      controller: 1 - field.board.myController,
      myController: field.board.myController,
    );
    handFanSelf.setChainOrders(chainSelfHand, negated: negatedSelfHand);
    handFanOpp.setChainOrders(chainOppHand, negated: negatedOppHand);
    // 区域堆：先全清再按映射写（否则上一次连锁的角标会留在墓地上）。
    for (final label in const [
      'self_grave',
      'opp_grave',
      'self_removed',
      'opp_removed',
      'self_extra',
      'opp_extra',
      'self_deck',
      'opp_deck',
    ]) {
      zoneGrid.setChainSequenceByLabel(
        label,
        chainByPile[label],
        negated: negatedByPile[label] ?? false,
      );
    }
    // 公开的卡组顶（MSG_DECK_TOP + REVERSE_DECK 语义）：只有 isReversed 才画。
    zoneGrid.setDeckTop(
      'self_deck',
      field.board.selfDeckTop,
      faceOpponent: false,
    );
    zoneGrid.setDeckTop(
      'opp_deck',
      field.board.oppDeckTop,
      faceOpponent: true,
    );
    final activatable = <String>{
      for (final action in select.selectedIdleActions)
        if (action.type == 5 &&
            (action.location == CARD_ZONE_MZONE ||
                action.location == CARD_ZONE_SZONE))
          zoneKeyOf(
            action.controller,
            action.location,
            action.locationSequence,
          ),
    };
    for (final entry in field.board.fieldCards.entries) {
      if (zoneGrid.at(entry.key) == null) continue;
      final highlighted =
          checked.contains(entry.key) ||
          confirmed.contains(entry.key) ||
          selectable.contains(entry.key);
      zoneGrid
        ..setSelectable(entry.key, highlighted)
        ..setChainSequence(
          entry.key,
          chainByZone[entry.key],
          negated: negatedByZone[entry.key] ?? false,
        )
        ..setAlert(entry.key, activatable.contains(entry.key));
    }
  }
}
