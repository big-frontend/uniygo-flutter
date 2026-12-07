import 'dart:async';
import 'dart:ui' as ui;

import 'package:biz/duel/field/card_confirm_state.dart';
import 'package:biz/duel/field/duel_field_state.dart';
import 'package:biz/duel/field/select_window_state.dart';
import 'package:biz/duel/models/chain_link.dart';
import 'package:biz/duel/models/field_zone_key.dart';
import 'package:biz/duel/models/lp_change_event.dart' show LpChangeKind;
import 'package:biz/duel/models/draw_animation_event.dart';
import 'package:biz/duel/models/summon_effect_event.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vector_math/vector_math.dart';

import '../duel_3d_game.dart';
import '../fx/chain_marker_component.dart';
import '../models/camera_shot.dart';
import '../models/field_layout.dart';
import '../components/card/card_state.dart';
import 'chain_order_map.dart';
import 'hud.dart';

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

/// Riverpod 状态 → 3D 场景指令的桥接器。
///
/// 在房间页 initState 经 [attach] 挂接 listenManual 订阅，
/// 把 DuelFieldState 的快照 diff / tick 事件翻译成 Duel3DGame 指令：
/// - zoneGrid → 立牌增删改
/// - summonEffectTick → 召唤特效 + 运镜 + 立牌登场
/// - drawAnimationTick → 抽牌飞牌
/// - selfLpEventId/opponentLpEventId → 伤害/回复数字 + 轻晃
/// - lastAttackFrom/To → 攻击前扑 + 命中爆发 + 震屏 + 高攻光束
/// - deckShuffleTick → 洗牌粒子
/// - selectWindowProvider → 地砖高亮（可选中/已勾选/放置目标）
class Duel3DBridge {
  Duel3DBridge({required this.game});

  final Duel3DGame game;

  final List<ProviderSubscription> _subs = [];

  /// 场景装配闸（B1）：onLoad 完成前 game 的 late 字段（zoneGrid/
  /// effects）不可触碰。
  final _gate = SceneReadyGate<DuelFieldState>();
  WidgetRef? _ref;

  /// 场景就绪前到达的抽牌事件（开场 5 张），ready 后补播一次。
  DrawAnimationEvent? _pendingDraw;
  int? _pendingDrawController;

  void attach(WidgetRef ref) {
    _ref = ref;
    _subs.addAll([
      ref.listenManual<DuelFieldState>(duelFieldProvider, _onFieldChanged),
      ref.listenManual(
        selectWindowProvider,
        (prev, next) => _syncHighlights(ref),
      ),
      ref.listenManual(
        cardConfirmProvider,
        (prev, next) => _syncHighlights(ref),
      ),
    ]);
    // 场景就绪后：回放就绪前缓存的最新快照（含 B2 的初始快照）。
    game.sceneReady.then((_) {
      if (_gate.isReady) return; // detach 后迟到回调防御
      final pending = _gate.markReadyAndTakePending();
      if (pending != null) {
        // 场景就绪时场上可能已经打完半个回合：直接落位，不补播入场动画，
        // 否则会像「加载页里突然在召唤」。
        game.zoneGrid.applySnapshot(pending.fieldCards, animateAdded: false);
      }
      final r = _ref;
      if (r != null) _syncHighlights(r);
      // 就绪前丢弃的抽牌补播（见 _onFieldChanged 的闸注释）。
      final pendingDraw = _pendingDraw;
      final pendingController = _pendingDrawController;
      _pendingDraw = null;
      _pendingDrawController = null;
      if (pendingDraw != null && pendingController != null) {
        _playDraw(pendingDraw, pendingController);
      }
    });
    // B2：listenManual 不推存量——主动回放初始快照与高亮，
    // 观战者中途进房（MSG_RELOAD_FIELD 先于 attach）也能拿到场面。
    _onFieldChanged(null, ref.read(duelFieldProvider), animateAdded: false);
    _syncHighlights(ref);
  }

  void detach() {
    for (final sub in _subs) {
      sub.close();
    }
    _subs.clear();
    _ref = null;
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
  void _syncHud(DuelFieldState state) {
    final self = game.handFanSelf;
    final opp = game.handFanOpp;
    self.setCodes(state.selfHand);
    // 对方手牌仍然只画**卡背**（卡号不外显），但把真实卡号交给扇形，
    // 这样点某一张能弹检查器（观战/公开手牌场景需要）。
    opp.setCodes(state.opponentHand);

    final phase = state.phase == DuelPhase.idle ? DuelPhase.dp : state.phase;
    final turn = state.turnCount <= 0 ? 1 : state.turnCount;
    final selfTurn = _isSelfTurn(state);
    game.phaseRail..setPhase(phase);

    game
      ..selfLabel = '$_selfName  ·  LP ${state.selfLp}'
      ..oppLabel = '$_oppName  ·  LP ${state.opponentLp}';
  }

  /// 我方名牌上的名字。协议不下发用户名，先用固定文案；
  /// 想接真实昵称时改这里一处即可（页面已有 `board.playerNameOf()`）。
  static const String _selfName = 'DUELIST';

  /// 对方名牌上的名字。
  static const String _oppName = 'NEON_RIVAL';

  /// 当前是否己方行动：`turnCount` 为奇数时先手方行动，先手方由
  /// `myController` 判定（先手 = controller 0 那一侧）。
  bool _isSelfTurn(DuelFieldState state) {
    final firstIsSelf = state.myController == 0;
    final odd = state.turnCount.isOdd;
    return firstIsSelf == odd;
  }

  // ───────────────────────── 场地快照 ─────────────────────────

  void _onFieldChanged(
    DuelFieldState? prev,
    DuelFieldState next, {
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
        next.drawAnimationTick != prev.drawAnimationTick) {
      _pendingDraw = next.drawAnimationEvent;
      _pendingDrawController = next.myController;
    }
    if (!_gate.offerSnapshot(next)) return;
    // 本帧是否有召唤/盖放事件：有的话，这张卡的入场动画交给
    // [_playSummon]（summon/set/flip 三种不同演出），这里不能再让它走
    // 默认的 appear——两条补间同时写 card.scale 会互相覆盖，实机表现为
    // 「先缩放一下、又突然跳到另一种缩放」。
    final summoning =
        prev != null &&
        next.summonEffectTick != prev.summonEffectTick &&
        next.summonEffectEvent != null;
    final summonedKey = summoning ? next.summonEffectEvent!.zoneKey : null;
    // 立牌摆放。离场去向要先算：applySnapshot 在同一个 diff 里就要知道
    // 消失的卡是「送墓 / 回卡组 / 回额外」，否则只能落到原地倒地。
    game.zoneGrid.applySnapshot(
      next.fieldCards,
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
        next.summonEffectTick != prev.summonEffectTick &&
        next.summonEffectEvent != null) {
      _playSummon(next);
    }

    // 抽牌
    if (prev != null &&
        next.drawAnimationTick != prev.drawAnimationTick &&
        next.drawAnimationEvent != null) {
      _playDraw(next.drawAnimationEvent!, next.myController);
    }

    // LP 变化：数字牌 + 名牌闪烁 + 震屏。
    //
    // 走 `lpChangeEvent`（带 kind：damage/recover/pay/set），而不是只看
    // delta 的正负——「支付代价」和「直接改值」以前都被当成伤害或回复，
    // 标签和配色都是错的。同侧同 kind 800ms 内的连续变动由 LpToastFeed
    // 合并累加（连击伤害不会飘一串数字）。
    if (prev != null &&
        next.lpChangeTick != prev.lpChangeTick &&
        next.lpChangeEvent != null) {
      final event = next.lpChangeEvent!;
      game.lpToast.show(event);
      final heal = event.kind == LpChangeKind.recover;
      if (event.player == next.myController) {
        game.selfPlate.flash(heal: heal);
      } else {
        game.oppPlate.flash(heal: heal);
      }
      game.cameraRig.shake(intensity: 0.12, duration: 0.3);
    }

    // 攻击宣言：按 attackEventId（单调递增）diff——字符串 key diff
    // 会吞掉「同攻击方+同目标」的连续攻击（biz 900ms 清理窗口期内
    // 第二次 MSG_ATTACK 无 diff）。
    if (prev != null &&
        next.attackEventId != prev.attackEventId &&
        next.lastAttackFrom != null) {
      _playAttack(next);
    }

    // 洗牌（主卡组/额外/手牌，表现一致：对应侧卡组槽位粒子爆发；
    // 3D 场地无手牌槽位，手牌洗牌锚到同侧卡组位）。
    if (prev != null && next.selfDeckShuffleTick != prev.selfDeckShuffleTick) {
      _playShuffle('self_deck');
    }
    if (prev != null && next.oppDeckShuffleTick != prev.oppDeckShuffleTick) {
      _playShuffle('opp_deck');
    }
    if (prev != null &&
        next.selfExtraShuffleTick != prev.selfExtraShuffleTick) {
      _playShuffle('self_deck');
    }
    if (prev != null && next.oppExtraShuffleTick != prev.oppExtraShuffleTick) {
      _playShuffle('opp_deck');
    }
    if (prev != null && next.handShuffleTick != prev.handShuffleTick) {
      final isSelf = next.handShufflePlayer == next.myController;
      _playShuffle(isSelf ? 'self_deck' : 'opp_deck');
    }

    // 连锁顺序标记（设计稿 `03 动效时间轴` 第 06 行）
    _syncChains(prev, next);
  }

  /// 连锁标记：每个新入链的卡在其卡槽上方弹一个 `CL<n>` 徽标，
  /// `CHAIN_END` 清空时一起收尾（240 ms 弹出见
  /// [ChainMarkerComponent.popDuration]）。
  final List<ChainMarkerComponent> _chainMarkers = [];

  void _syncChains(DuelFieldState? prev, DuelFieldState next) {
    final chains = next.chains;
    if (chains.isEmpty) {
      for (final marker in _chainMarkers) {
        if (marker.isMounted) marker.hide();
      }
      _chainMarkers.clear();
      return;
    }
    if (prev != null && chains.length <= prev.chains.length) return;
    // 只给新入链的环补徽标：已弹过的序号不变，重复 show 会重播弹出。
    for (var i = _chainMarkers.length; i < chains.length; i++) {
      final marker = ChainMarkerComponent(
        camera: game.camera,
        anchor: _chainAnchor(chains[i]),
      );
      game.world.add(marker);
      marker.show(i + 1);
      _chainMarkers.add(marker);
    }
  }

  /// 连锁徽标的挂点：卡槽立牌正上方；卡不在场上（手牌/墓地发动的效果）
  /// 时落到场地中央上方，避免锚点跳成世界原点。
  Vector3 _chainAnchor(ChainLink link) {
    var zone = link.zone;
    var sequence = link.sequence;
    if ((zone & CARD_ZONE_FZONE) != 0) {
      zone = CARD_ZONE_SZONE;
      sequence = 5;
    }
    final center = game.zoneGrid.slotCardCenter(
      '${link.controller}_${zone}_$sequence',
    );
    return (center ?? Vector3(0, 0, 0)) + Vector3(0, 0.95, 0);
  }

  /// 本次快照消失卡槽的离场去向（设计稿 `03 动效时间轴` 第 02/04/05 行）。
  ///
  /// 去向只能从 [DuelFieldState.cardMoveEvent] 拿（`fieldCards` 的 diff 只
  /// 知道「没了」）：`toLocation` 0x10=墓地 / 0x01=卡组 / 0x40=额外。
  /// 其余去向（除外 / 手牌 / 超量素材）设计稿没有专门轨迹，返回空表让
  /// 立牌退回原地倒地。
  ///
  /// 已知限制：biz 约定同帧多条移动只保留最后一条事件，所以同帧多张卡
  /// 同时离场时只有最后一张有精确轨迹。
  /// 任意卡牌移动的飞牌演出（room1 的 CardMoveAnimator 语义）。
  ///
  /// room3 之前只有「消失的卡」的三种离场轨迹，回手/上场这类移动是**瞬移**，
  /// 实机看起来像 bug。这里用 [CardMoveFlightComponent] 补一条弧线。
  void _playCardMove(DuelFieldState? prev, DuelFieldState next) {
    final event = next.cardMoveEvent;
    if (prev == null || event == null) return;
    if (next.cardMoveTick == prev.cardMoveTick) return;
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
    game.cardMoveFlight.fly(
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
    DuelFieldState state,
  ) {
    // 场地魔法在 fieldCards 里归一化为魔陷区 5 号位（与 biz 一致）。
    var z = zone;
    var seq = sequence;
    if ((z & CARD_ZONE_FZONE) != 0) {
      z = CARD_ZONE_SZONE;
      seq = 5;
    }
    if (z == CARD_ZONE_HAND) {
      final isSelf = controller == state.myController;
      final count = isSelf ? state.selfHand.length : state.opponentHand.length;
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
    return game.zoneGrid.slotCardCenter(key);
  }

  Map<String, CardExit> _exitDestinations(
    DuelFieldState? prev,
    DuelFieldState next,
  ) {
    final event = next.cardMoveEvent;
    if (prev == null || event == null) return const {};
    if (next.cardMoveTick == prev.cardMoveTick) return const {};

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
      game.effects.playDrawFlight(
        deckCenter,
        toSelf: isSelf,
        index: i,
        faceCode: faceCode,
        duration: opening ? 0.4 : 0.32,
        targetOverride: Field3DLayout.handFanTarget(i, count, self: isSelf),
      );
    }
  }

  void _playSummon(DuelFieldState state) {
    final event = state.summonEffectEvent!;
    final fx = event.type;
    final ground = game.zoneGrid.slotGroundCenter(event.zoneKey);
    if (ground != null) {
      game.effects.playSummonFx(ground, fx);
    }
    // 立牌登场动画（快照已插入该卡，升级为对应入场）。
    // 穷举 enum switch：枚举重命名/新增值时编译期报错，不再静默落到默认。
    final card = game.zoneGrid.at(event.zoneKey);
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
      game.zoneGrid.playEntrance(event.zoneKey, entrance);
    }
    // 运镜：推近特写后回默认位
    if (ground != null) {
      game.cameraRig.flyTo(
        CameraShot(
          // 新机位离场地前缘很近（z≈3.9），特写只能抬高、不能后撤。
          position: Vector3(ground.x * 0.5, 3.6, ground.z + 1.6),
          target: Vector3(ground.x, 0.5, ground.z),
          duration: 0.5,
        ),
      );
      game.cameraRig.enqueue(
        CameraShot(
          position: Field3DLayout.defaultCameraPosition.clone(),
          target: Field3DLayout.defaultCameraTarget.clone(),
          duration: 0.8,
        ),
      );
    }
  }

  void _playAttack(DuelFieldState state) {
    final fromKey = state.lastAttackFrom!;
    final toKey = state.lastAttackTo;
    if (game.zoneGrid.at(fromKey) == null) return;
    // 冲刺起点要在 lunge 之前定格：lunge 会持续改卡的位置，
    // 命中回调里读到的已经是扑到一半的位置，算不出被打方的滑退方向。
    final attackerOrigin = game.zoneGrid.slotCardCenter(fromKey);
    final targetPos = toKey != null
        ? game.zoneGrid.slotCardCenter(toKey)
        : null;
    // 直接攻击时冲向对方牌手锚点（新机位下 -3.4 会落到画面外，收到 -2.4）
    final impactPos = targetPos ?? Vector3(0, 0.8, -2.4);
    // 卡牌平铺后卡心离地只有 0.03：命中特效/光束要抬到卡面上方，
    // 否则半张闪光片和整根光束都会被地砖切掉一半。
    final fxPos = impactPos + Vector3(0, 0.10, 0);
    // 战斗信息牌：攻守双方的名字 + ATK/DEF（直接攻击只弹攻方一块）。
    // 锚点用卡位中心，牌面自己再抬高 0.7；缺锚点时跳过，不影响其它演出。
    final battle = state.battlePresentation;
    final attackAnchor = game.zoneGrid.slotCardCenter(fromKey);
    if (battle != null && attackAnchor != null) {
      game.battlePanel.show(
        battle,
        attackerAnchor: attackAnchor,
        defenderAnchor: toKey == null
            ? null
            : game.zoneGrid.slotCardCenter(toKey),
      );
    }
    game.zoneGrid.lunge(
      fromKey,
      impactPos,
      onImpact: () {
        // 被打方沿「攻击者 → 目标」方向滑退 220ms（设计稿第 07 行
        // 「冲刺 180 + 命中 220」）。目标为空 = 直接攻击，没有立牌可推。
        if (toKey != null && attackerOrigin != null) {
          game.zoneGrid.shove(toKey, impactPos - attackerOrigin);
        }
        game.effects.playImpactFx(fxPos);
        game.cameraRig.shake(intensity: 0.22, duration: 0.4);
      },
    );
    // 高攻怪追加光束
    final atkValue = state.fieldCards[fromKey]?.attack ?? 0;
    if (atkValue >= 2000) {
      final from = game.zoneGrid.slotCardCenter(fromKey);
      if (from != null) {
        game.effects.playBeamFx(from + Vector3(0, 0.10, 0), fxPos);
      }
    }
  }

  void _playShuffle(String deckLabel) {
    final center = _slotGroundCenter(deckLabel);
    if (center == null) return;
    // 09 行「切洗」：卡堆抖动 280ms + 粒子爆发两条独立时间轴同时跑。
    unawaited(game.effects.playDeckShuffle(center));
    game.effects.particles.burst(
      origin: center + Vector3(0, 0.2, 0),
      color: const ui.Color(0xFF9FE8FF),
      count: 14,
      speed: 1.6,
      life: 0.6,
    );
  }

  Vector3? _slotGroundCenter(String slotLabel) {
    for (final slot in game.slots) {
      if (slot.label == slotLabel) return slot.center;
    }
    return null;
  }

  // ───────────────────────── 高亮同步 ─────────────────────────

  void _syncHighlights(WidgetRef ref) {
    // B1 闸：zoneGrid 未装配时丢弃高亮同步
    // （就绪后的快照回放会补一次全量同步）。
    if (!_gate.offerEvent()) return;
    final select = ref.read(selectWindowProvider);
    final selectN = ref.read(selectWindowProvider.notifier);
    final confirm = ref.read(cardConfirmProvider);

    game.zoneGrid.clearHighlights();

    final selectable = selectN.inlineSelectableFieldKeys;
    final checked = selectN.inlineSelectedFieldKeys;
    final placeTargets = select.placeTargetFieldKeys;
    final confirmed = confirm.confirmedFieldSlotKeys;

    for (final key in placeTargets) {
      game.zoneGrid.setSlotHighlight(key, SlotHighlight.placeTarget);
    }
    for (final key in selectable) {
      game.zoneGrid.setSlotHighlight(key, SlotHighlight.selectable);
    }
    for (final key in checked) {
      game.zoneGrid.setSlotHighlight(key, SlotHighlight.checked);
    }
    for (final key in confirmed) {
      game.zoneGrid.setSlotHighlight(key, SlotHighlight.checked);
    }

    // 手牌上扬：可选中 / 已勾选 / 单选高亮三种态都让卡微微抬起
    // （设计稿《03 动效时间轴》第 09 行，与地砖/立牌高亮同一时机）。
    game.handFanSelf.setSelection({
      ...selectN.inlineSelectableHandSequences,
      ...selectN.inlineSelectedHandSequences,
    });

    // 场上卡描边 / 连锁角标 / 红点提醒
    //
    // 三个态各自独立，全部由这里算好后写给组件层（CardComponent 只负责画）：
    // - 描边：可选中或已勾选
    // - 左上角 CLn：该卡在连锁链上的位置（field.chains 的下标 + 1）
    // - 右上角红点：当前窗口这张卡有「发动效果」动作可选
    final field = ref.read(duelFieldProvider);
    // 连锁序号：场上卡槽 / 手牌下标 / 区域堆 label 三套映射各取所需。
    // 手牌与牌堆的角标此前缺失——玩家在墓地发动的卡看不到 CL，
    // 手上发动时卡片也没有角标（room1 的 hand.dart 一直有）。
    final chainByZone = chainOrderByZoneKey(field.chains);
    final chainSelfHand = chainOrderByHandSequence(
      field.chains,
      controller: field.myController,
      myController: field.myController,
    );
    final chainOppHand = chainOrderByHandSequence(
      field.chains,
      controller: 1 - field.myController,
      myController: field.myController,
    );
    final chainByPile = chainOrderByPileLabel(
      field.chains,
      myController: field.myController,
    );
    game.handFanSelf.setChainOrders(chainSelfHand);
    game.handFanOpp.setChainOrders(chainOppHand);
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
      game.zoneGrid.setChainSequenceByLabel(label, chainByPile[label]);
    }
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
    for (final entry in field.fieldCards.entries) {
      if (game.zoneGrid.at(entry.key) == null) continue;
      final highlighted =
          checked.contains(entry.key) ||
          confirmed.contains(entry.key) ||
          selectable.contains(entry.key);
      game.zoneGrid
        ..setSelectable(entry.key, highlighted)
        ..setChainSequence(entry.key, chainByZone[entry.key])
        ..setAlert(entry.key, activatable.contains(entry.key));
    }
  }
}
