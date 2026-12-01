import 'dart:async';
import 'dart:ui' as ui;

import 'package:biz/duel/field/card_confirm_state.dart';
import 'package:biz/duel/field/duel_field_state.dart';
import 'package:biz/duel/field/select_window_state.dart';
import 'package:biz/duel/models/chain_link.dart';
import 'package:biz/duel/models/draw_animation_event.dart';
import 'package:biz/duel/models/summon_effect_event.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vector_math/vector_math.dart';

import '../duel_3d_game.dart';
import '../fx/chain_marker_component.dart';
import '../models/camera_shot.dart';
import '../models/field_layout.dart';
import '../models/standee_state.dart';
import 'field_3d_mapper.dart';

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
/// - fieldCards → 立牌增删改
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

  /// 己方/对方 LP 数字的世界锚点（贴近半场外沿，且保证在画面内）。
  /// 机位对齐设计稿后俯角 63.7°、fovY 61.1°，抬高到 y≥1.2 的对方侧点
  /// 会被顶出画幅（原 (-2.4,1.2,-3.2) 投影 y=-23），故压低并内收。
  static final Vector3 selfLpAnchor = Vector3(2.4, 1.0, 2.6);
  static final Vector3 oppLpAnchor = Vector3(-2.4, 0.8, -2.2);

  /// 场景装配闸（B1）：onLoad 完成前 game 的 late 字段（standees/
  /// zoneGrid/effects）不可触碰。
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
        game.standees.applySnapshot(
          mapFieldCards(pending.fieldCards),
          animateAdded: false,
        );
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
    // 立牌摆放。离场去向要先算：applySnapshot 在同一个 diff 里就要知道
    // 消失的卡是「送墓 / 回卡组 / 回额外」，否则只能落到原地倒地。
    game.standees.applySnapshot(
      mapFieldCards(next.fieldCards),
      animateAdded: animateAdded,
      exits: _exitDestinations(prev, next),
    );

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

    // LP 变化
    if (prev != null && next.selfLpEventId != prev.selfLpEventId) {
      final delta = next.selfLpDelta;
      game.effects.playDamageNumber(selfLpAnchor, delta.abs(), heal: delta > 0);
      game.cameraRig.shake(intensity: 0.12, duration: 0.3);
    }
    if (prev != null && next.opponentLpEventId != prev.opponentLpEventId) {
      final delta = next.opponentLpDelta;
      game.effects.playDamageNumber(oppLpAnchor, delta.abs(), heal: delta > 0);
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
    if ((zone & zoneField) != 0) {
      zone = zoneSpellTrap;
      sequence = 5;
    }
    final center = game.standees.slotStandeeCenter(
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
  Map<String, StandeeExit> _exitDestinations(
    DuelFieldState? prev,
    DuelFieldState next,
  ) {
    final event = next.cardMoveEvent;
    if (prev == null || event == null) return const {};
    if (next.cardMoveTick == prev.cardMoveTick) return const {};

    final StandeeExit exit;
    if (event.toLocation == zoneGrave) {
      exit = StandeeExit.grave;
    } else if (event.toLocation == zoneDeck) {
      exit = StandeeExit.deck;
    } else if (event.toLocation == zoneExtra) {
      exit = StandeeExit.extra;
    } else {
      return const {};
    }

    // 场地魔法（FZONE 0x100）在 fieldCards 里归一化为魔陷区 5 号位，
    // 与 biz 的 _normalizeFieldZone 保持一致，否则 from key 对不上。
    var zone = event.fromLocation;
    var sequence = event.fromSequence;
    if ((zone & zoneField) != 0) {
      zone = zoneSpellTrap;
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
    final fx = mapSummonFx(event.type);
    final ground = game.standees.slotGroundCenter(event.zoneKey);
    if (ground != null) {
      game.effects.playSummonFx(ground, fx);
    }
    // 立牌登场动画（快照已插入该卡，升级为对应入场）。
    // 穷举 enum switch（对照 mapSummonFx）：枚举重命名/新增值时
    // 编译期报错，不再静默落到默认。
    final standee = game.standees.at(event.zoneKey);
    if (standee != null) {
      final entrance = switch (event.type) {
        SummonEffectType.flip => StandeeEntrance.flip,
        SummonEffectType.set => StandeeEntrance.set,
        SummonEffectType.normal ||
        SummonEffectType.special ||
        SummonEffectType.ritual ||
        SummonEffectType.fusion ||
        SummonEffectType.synchro ||
        SummonEffectType.xyz ||
        SummonEffectType.link => StandeeEntrance.summon,
      };
      standee.playEntrance(entrance);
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
    final attacker = game.standees.at(fromKey);
    if (attacker == null) return;
    // 冲刺起点要在 lunge 之前定格：lunge 会持续改 attacker.position，
    // 命中回调里读到的已经是扑到一半的位置，算不出被打方的滑退方向。
    final attackerOrigin = game.standees.slotStandeeCenter(fromKey);
    final targetPos = toKey != null
        ? game.standees.slotStandeeCenter(toKey)
        : null;
    // 直接攻击时冲向对方牌手锚点（新机位下 -3.4 会落到画面外，收到 -2.4）
    final impactPos = targetPos ?? Vector3(0, 0.8, -2.4);
    // 卡牌平铺后卡心离地只有 0.03：命中特效/光束要抬到卡面上方，
    // 否则半张闪光片和整根光束都会被地砖切掉一半。
    final fxPos = impactPos + Vector3(0, 0.10, 0);
    attacker.lunge(
      impactPos,
      onImpact: () {
        // 被打方沿「攻击者 → 目标」方向滑退 220ms（设计稿第 07 行
        // 「冲刺 180 + 命中 220」）。目标为空 = 直接攻击，没有立牌可推。
        if (toKey != null && attackerOrigin != null) {
          game.standees.at(toKey)?.shove(impactPos - attackerOrigin);
        }
        game.effects.playImpactFx(fxPos);
        game.cameraRig.shake(intensity: 0.22, duration: 0.4);
      },
    );
    // 高攻怪追加光束
    final atkValue = state.fieldCards[fromKey]?.attack ?? 0;
    if (atkValue >= 2000) {
      final from = game.standees.slotStandeeCenter(fromKey);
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
    // B1 闸：zoneGrid/standees 未装配时丢弃高亮同步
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

    // 立牌描边：可选中=青，已勾选=绿
    final field = ref.read(duelFieldProvider);
    for (final entry in field.fieldCards.entries) {
      final standee = game.standees.at(entry.key);
      if (standee == null) continue;
      if (checked.contains(entry.key) || confirmed.contains(entry.key)) {
        standee.setGlow(const ui.Color(0xFF7CFF6B));
      } else if (selectable.contains(entry.key)) {
        standee.setGlow(const ui.Color(0xFF37E2FF));
      } else {
        standee.setGlow(null);
      }
    }
  }
}
