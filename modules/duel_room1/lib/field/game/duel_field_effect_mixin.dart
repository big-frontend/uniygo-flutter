import 'dart:async';
import 'dart:ui' as ui;

import 'package:biz/duel/states/duel_attack_state.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/states/duel_shuffle_state.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/util/field_zone_key.dart' show parseZoneKey, zoneKeyOf;
import 'package:cardlive/cardlive.dart';
import 'package:duelink/duelink.dart'
    show CARD_ZONE_HAND, CARD_ZONE_MZONE, CARD_ZONE_SZONE;
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import '../components/hand_fan/hand_fan_component.dart';
import '../components/player_status/player_status_card_component.dart';
import '../components/zone/zone_grid_component.dart';
import '../util/duel_field_layout.dart';
import '../vfx/battle_presentation_component.dart';
import '../vfx/card_destroy_feedback.dart';
import '../vfx/card_flight_component.dart';
import '../vfx/card_move_geometry.dart';
import '../vfx/field_feedback_component.dart';
import '../vfx/field_relation_overlay.dart';
import '../vfx/summon_effect_spec.dart';

/// 抽卡/发牌动画：双方各一条 FIFO 队列 + Flame 飞行动画调度。
///
/// 从 `DuelFieldPage` 收敛而来：队列状态、隐藏下标、播放中标志都属于
/// 表现层节奏，与 Riverpod 无关；页面只负责把 [DrawAnimationEvent] 推入
/// [submitDrawEvent]，并在 HUD 可见性变化时调用 [resumePendingDrawFlights]。
mixin DuelFieldEffectMixin on FlameGame {
  /// 己方（底部）与对方（顶部）手牌栏。
  HandFanComponent get handFanSelfComponent;
  HandFanComponent get handFanOppComponent;

  /// 场上卡层：提供各牌堆组件，由回放层按洗切 tick 直接触发。
  ZoneGridComponent get fieldCardsComponent;

  /// 当前场地/表现状态（直接读取游戏缓存的领域状态）。
  DuelBoardState get boardState;

  /// 当前攻击演出会话（独立子状态）。
  DuelAttackState get attackState;
  DuelStatusState get statusState;
  CardConfirmState get confirmState;
  DuelLpState get lpState;
  DuelShuffleState get shuffleState;

  /// 外部注入的被动表现组件与坐标/卡图查询（回放层负责编排）。
  BattlePresentationComponent get battlePresentationComponent;
  SummonQueueDriver get summonDriver;
  FieldFeedbackComponent get fieldFeedbackComponent;
  FieldRelationOverlay get fieldRelationOverlay;
  PlayerStatusCardComponent get selfStatusComponent;
  PlayerStatusCardComponent get oppStatusComponent;
  void shakeCamera({double intensity, double duration});
  Vector2? worldPositionForZoneKey(String zoneKey);
  Vector2? boardPositionForZoneKey(String zoneKey);
  double get columnStretch;
  double get columnExtension;
  Offset worldToWidget(Vector2 point);
  Future<ui.Image?> loadCardImage(int code);

  /// 卡组槽位屏幕矩形（飞行起点）。
  Rect deckSlotWidgetRect(bool isSelf);

  /// 该移动事件是否已由连锁暂存压住（改为放行时再补播）。
  bool isDeferredMoveEvent(CardMoveEvent event);

  /// 连锁暂存放行时补播飞牌动画（与常规移动同一条演出）。
  ///
  /// [chainFailure]/[chainSequence] 非空时飞牌途中继续画失效覆盖层与连锁
  /// 序号；被破坏离场时无论有无连锁失败都改用裂纹破坏样式，落地即隐藏。
  void playDeferredCardMove(
    CardMoveEvent event, {
    ChainFailure? chainFailure,
    int? chainSequence,
  }) => _playCardMoveEvent(
    event,
    chainFailure: chainFailure,
    chainSequence: chainSequence,
  );

  void resetCameraTransform();

  /// 抽卡飞行动画注册表（新对局统一清除）。
  final Set<CardFlightComponent> _flights = {};

  /// 移动飞牌注册表（本 mixin 的回放逻辑读写）。
  final Set<CardFlightComponent> moveFlights = {};

  /// 移动飞牌期间隐藏的目标槽位 key（controller_zone_sequence）。
  final Set<String> concealedMoveTargetKeys = {};

  // ───────────────────────── 快照事件游标（原 VFX 组件内的 tick diff 收敛到回放层）─────────────────────────
  int _lastSummonTick = 0;
  int _lastCardMoveTick = 0;
  int _lastSelfDeckShuffleTick = 0;
  int _lastOppDeckShuffleTick = 0;
  int _lastSelfExtraShuffleTick = 0;
  int _lastOppExtraShuffleTick = 0;
  int _summonGeneration = 0;
  bool _vfxPrimed = false;

  // ── 场地事件游标（r1 补齐的 r3 对齐反馈）──
  int _lastSwapTick = 0;
  int _lastGraveDeckSwapTick = 0;
  int _lastSetCardShuffleCount = 0;
  int _lastTagSwapTick = 0;
  int _lastMatchKillTick = 0;
  int _lastDeckTopRevealTick = 0;
  int _lastReverseDeckTick = 0;

  // ── 抽卡队列 ──

  final DrawAnimationQueue _drawQueueSelf = DrawAnimationQueue();
  final DrawAnimationQueue _drawQueueOpp = DrawAnimationQueue();

  bool _drawPlayingSelf = false;
  bool _drawPlayingOpp = false;

  /// 事件 id → 入队时预隐藏的手牌下标。
  final Map<int, List<int>> _concealedDrawTargets = {};

  /// HUD 是否可见（手牌栏可见时才播抽卡动画）。
  bool get handBarsVisible;

  DrawAnimationQueue _drawQueueOf(DrawAnimationEvent event) =>
      event.player == boardState.myController ? _drawQueueSelf : _drawQueueOpp;

  /// 提交一条抽卡事件：入队、预隐藏目标卡位，必要时开播。
  void submitDrawEvent(DrawAnimationEvent event) {
    final isSelf = event.player == boardState.myController;
    switch (_drawQueueOf(event).submit(event)) {
      case DrawQueueSubmitResult.started:
        _concealedDrawTargets[event.id] = concealDrawTargets(event);
        _playActiveDrawFlight(isSelf);
      case DrawQueueSubmitResult.enqueued:
        _concealedDrawTargets[event.id] = concealDrawTargets(event);
      case DrawQueueSubmitResult.patchedActive:
      case DrawQueueSubmitResult.patchedQueued:
        break;
    }
  }

  /// 新对局开始：丢弃未播完的动画与排队事件。
  void clearDrawQueue() {
    _drawQueueSelf.clear();
    _drawQueueOpp.clear();
    _drawPlayingSelf = false;
    _drawPlayingOpp = false;
    _concealedDrawTargets.clear();
    cancelDrawFlights();
  }

  /// HUD 由隐藏转为可见时，补播停留期间排队但未播放的动画。
  void resumePendingDrawFlights() {
    _playActiveDrawFlight(true);
    _playActiveDrawFlight(false);
  }

  void _playActiveDrawFlight(bool isSelf) {
    if (!handBarsVisible) return;
    final queue = isSelf ? _drawQueueSelf : _drawQueueOpp;
    if (isSelf ? _drawPlayingSelf : _drawPlayingOpp) return;
    final active = queue.active;
    if (active == null) return;
    // 注意顺序：先取再删。反过来写会永远读到空列表——飞行目标为空时
    // playDrawFlight 直接 onDone，逐张 reveal 永远不触发，手牌就永久
    // 停在「已隐藏」状态（表现为整只手牌不显示，但张数是错的）。
    final indices = _concealedDrawTargets[active.id] ?? const [];
    _concealedDrawTargets.remove(active.id);
    if (isSelf) {
      _drawPlayingSelf = true;
    } else {
      _drawPlayingOpp = true;
    }
    playDrawFlight(active, indices, () {
      if (isSelf) {
        _drawPlayingSelf = false;
      } else {
        _drawPlayingOpp = false;
      }
      if (queue.drain() != null) _playActiveDrawFlight(isSelf);
    });
  }

  List<int> concealDrawTargets(DrawAnimationEvent event) {
    final bar = event.player == boardState.myController
        ? handFanSelfComponent
        : handFanOppComponent;
    return bar.concealTrailing(event.codes.length);
  }

  void playDrawFlight(
    DrawAnimationEvent event,
    List<int> targetIndices,
    VoidCallback onDone,
  ) {
    final isSelf = event.player == boardState.myController;
    final bar = isSelf ? handFanSelfComponent : handFanOppComponent;
    if (targetIndices.isEmpty) {
      // 兜底：没有可飞的目标（事件被合并/丢弃）时把隐藏的卡全部揭示，
      // 否则这一手牌会永久不可见。
      bar.revealAll();
      onDone();
      return;
    }
    final targets = [for (final i in targetIndices) bar.cardSlotRect(i)];
    late final CardFlightComponent flight;
    flight = CardFlightComponent(
      codes: event.codes,
      faceUp: isSelf || event.revealCard,
      source: deckSlotWidgetRect(isSelf),
      targets: targets,
      // 飞行卡尺寸与手牌栏当前局部缩放一致，落地不跳变。
      cardSize: bar.cardSize,
      onCardArrived: (i) {
        if (i < targetIndices.length) bar.reveal(targetIndices[i]);
      },
      onAllDone: () {
        _flights.remove(flight);
        onDone();
      },
    );
    _flights.add(flight);
    camera.viewport.add(flight);
  }

  /// 新对局：取消未播完的飞行并揭示全部手牌。
  void cancelDrawFlights() {
    resetCameraTransform();
    for (final flight in _flights.toList()) {
      flight.removeFromParent();
    }
    _flights.clear();
    for (final flight in moveFlights.toList()) {
      flight.removeFromParent();
    }
    moveFlights.clear();
    if (concealedMoveTargetKeys.isNotEmpty) {
      concealedMoveTargetKeys.clear();
      fieldCardsComponent.rebuild();
    }
    handFanSelfComponent.revealAll();
    handFanOppComponent.revealAll();
  }

  // ───────────────────────── VFX 回放：由快照驱动被动组件 ─────────────────────────

  /// 场景/热重载重建 VFX 组件后复位事件游标，避免重播历史事件。
  void primeVfxState() {
    _lastSummonTick = boardState.summonEffectTick;
    _lastCardMoveTick = boardState.cardMoveTick;
    _lastSelfDeckShuffleTick = shuffleState.selfDeckShuffleTick;
    _lastOppDeckShuffleTick = shuffleState.oppDeckShuffleTick;
    _lastSelfExtraShuffleTick = shuffleState.selfExtraShuffleTick;
    _lastOppExtraShuffleTick = shuffleState.oppExtraShuffleTick;
    _lastSwapTick = boardState.swapTick;
    _lastGraveDeckSwapTick = boardState.graveDeckSwapTick;
    _lastSetCardShuffleCount = shuffleState.setCardShuffleCount;
    _lastTagSwapTick = statusState.tagSwapTick;
    _lastMatchKillTick = statusState.matchKillTick;
    _lastDeckTopRevealTick = confirmState.deckTopRevealTick;
    _lastReverseDeckTick = confirmState.reverseDeckTick;
    _summonGeneration++;
    _vfxPrimed = true;
    fieldRelationOverlay.prime();
    syncBattlePresentation();
  }

  /// 状态更新后调用：同步战斗表现，并分发抽卡以外的特效事件。
  void syncVfxState() {
    if (!_vfxPrimed) {
      primeVfxState();
      return;
    }
    syncBattlePresentation();
    if (boardState.summonEffectTick != _lastSummonTick) {
      _lastSummonTick = boardState.summonEffectTick;
      final event = boardState.summonEffectEvent;
      if (event != null) unawaited(_enqueueSummon(event));
    }
    if (boardState.cardMoveTick != _lastCardMoveTick) {
      _lastCardMoveTick = boardState.cardMoveTick;
      final event = boardState.cardMoveEvent;
      // 连锁组建期作为代价离场的卡：动画压到结果落定、卡真正离开时再播
      // （否则卡还暂留在原位，却先飞出一条重复的牌影）。
      if (event != null && !isDeferredMoveEvent(event)) {
        _playCardMoveEvent(event);
      }
    }
    _syncPileShuffle();
    _syncFieldEventEffects();
  }

  /// 对齐 r3 的场外事件反馈：交换、墓地/卡组交换、盖卡换位、Tag 换人、
  /// Match Kill、牌组顶翻开/整副翻开。只消费新增 tick，不重复触发。
  void _syncFieldEventEffects() {
    if (boardState.swapTick != _lastSwapTick) {
      _lastSwapTick = boardState.swapTick;
      fieldFeedbackComponent.playFieldSwap();
      shakeCamera(intensity: 10, duration: 0.22);
    }
    if (boardState.graveDeckSwapTick != _lastGraveDeckSwapTick) {
      _lastGraveDeckSwapTick = boardState.graveDeckSwapTick;
      _playGraveDeckSwap(boardState.graveDeckSwapPlayer);
    }
    if (shuffleState.setCardShuffleCount != _lastSetCardShuffleCount) {
      _lastSetCardShuffleCount = shuffleState.setCardShuffleCount;
      final keys = <String>{};
      for (final loc in [
        ...shuffleState.setCardShuffleFrom,
        ...shuffleState.setCardShuffleOverlay,
      ]) {
        keys.add(
          boardState.fieldCardKey(loc.controller, loc.location, loc.sequence),
        );
      }
      fieldRelationOverlay.flashSlots(
        keys,
        color: DuelTheme.gold,
        duration: 0.55,
      );
    }
    if (statusState.tagSwapTick != _lastTagSwapTick) {
      _lastTagSwapTick = statusState.tagSwapTick;
      final isSelf = statusState.tagSwapPlayer == boardState.myController;
      (isSelf ? handFanSelfComponent : handFanOppComponent).playShuffle();
      fieldFeedbackComponent.playTagSwap();
      fieldRelationOverlay.flashSlots(
        [isSelf ? 'self_deck' : 'opp_deck'],
        color: const Color(0xFF9FE8FF),
        duration: 0.6,
      );
    }
    if (statusState.matchKillTick != _lastMatchKillTick) {
      _lastMatchKillTick = statusState.matchKillTick;
      fieldFeedbackComponent.playMatchKill();
      shakeCamera(intensity: 22, duration: 0.5);
    }
    if (confirmState.deckTopRevealTick != _lastDeckTopRevealTick) {
      _lastDeckTopRevealTick = confirmState.deckTopRevealTick;
      final player = confirmState.deckTopRevealPlayer;
      final top = confirmState.deckTops[player];
      if (top != null && top.isReversed) {
        fieldRelationOverlay.flashSlots(
          [player == boardState.myController ? 'self_deck' : 'opp_deck'],
          color: DuelTheme.accent,
          duration: 0.65,
        );
      }
    }
    if (confirmState.reverseDeckTick != _lastReverseDeckTick) {
      _lastReverseDeckTick = confirmState.reverseDeckTick;
      fieldRelationOverlay.flashSlots(
        const ['self_deck', 'opp_deck'],
        color: DuelTheme.accent,
        duration: 0.7,
      );
    }
  }

  /// MSG_SWAP_GRAVE_DECK：从该玩家的墓地向主卡组飞一张卡背。
  void _playGraveDeckSwap(int player) {
    if (size.x <= 0 || size.y <= 0) return;
    final isSelf = player == boardState.myController;
    final zoom = camera.viewfinder.zoom;
    final gravePos = isSelf
        ? Offset(DuelFieldLayout.lastColX, DuelFieldLayout.monsterY)
        : Offset(DuelFieldLayout.colX[0], -DuelFieldLayout.monsterY);
    final deckPos = DuelFieldLayout.deckSlotPos(isSelf: isSelf);
    Rect rectAt(Offset boardPos) {
      final center = worldToWidget(
        Vector2(boardPos.dx * columnStretch, boardPos.dy),
      );
      return Rect.fromCenter(
        center: center,
        width: DuelFieldLayout.slotWidth * zoom,
        height: DuelFieldLayout.slotHeight * zoom,
      );
    }

    final source = rectAt(gravePos);
    final target = rectAt(deckPos);
    late final CardFlightComponent flight;
    flight = CardFlightComponent(
      codes: const [0],
      faceUp: false,
      source: source,
      targets: [target],
      cardSize: target.size,
      perCardDuration: 0.55,
      stagger: 0,
      onCardArrived: (_) {},
      onAllDone: () {
        _flights.remove(flight);
      },
    );
    _flights.add(flight);
    camera.viewport.add(flight);
  }

  /// 洗切信号按侧独立 tick 分发：直接让对应牌堆组件播自己的洗切动画。
  void _syncPileShuffle() {
    if (shuffleState.selfDeckShuffleTick != _lastSelfDeckShuffleTick) {
      _lastSelfDeckShuffleTick = shuffleState.selfDeckShuffleTick;
      fieldCardsComponent.pileOf('self_deck')?.playShuffle();
    }
    if (shuffleState.oppDeckShuffleTick != _lastOppDeckShuffleTick) {
      _lastOppDeckShuffleTick = shuffleState.oppDeckShuffleTick;
      fieldCardsComponent.pileOf('opp_deck')?.playShuffle();
    }
    if (shuffleState.selfExtraShuffleTick != _lastSelfExtraShuffleTick) {
      _lastSelfExtraShuffleTick = shuffleState.selfExtraShuffleTick;
      fieldCardsComponent.pileOf('self_extra')?.playShuffle();
    }
    if (shuffleState.oppExtraShuffleTick != _lastOppExtraShuffleTick) {
      _lastOppExtraShuffleTick = shuffleState.oppExtraShuffleTick;
      fieldCardsComponent.pileOf('opp_extra')?.playShuffle();
    }
  }

  void syncBattlePresentation() {
    final presentation = attackState.battlePresentation;
    Offset? attacker;
    Offset? defender;
    Offset? directTarget;
    if (presentation != null) {
      final start = worldPositionForZoneKey(presentation.attackerZoneKey);
      if (start != null) attacker = Offset(start.x, start.y);
      if (presentation.defenderZoneKey != null) {
        final end = worldPositionForZoneKey(presentation.defenderZoneKey!);
        if (end != null) defender = Offset(end.x, end.y);
      } else {
        if (attacker != null && size.x > 0 && size.y > 0) {
          final towardTop =
              parseZoneKey(presentation.attackerZoneKey)?.controller ==
              boardState.myController;
          // 玩家目标固定在屏幕边缘中心，再转换到光束所在的世界坐标。
          // 不沿用攻击卡的列坐标，也不随相机缩放/平移偏离屏幕中心。
          final target = camera.globalToLocal(
            Vector2(size.x / 2, towardTop ? 0 : size.y),
          );
          directTarget = Offset(target.x, target.y);
        }
      }
    }
    battlePresentationComponent.syncState(
      presentation: presentation,
      attacker: attacker,
      defender: defender,
      directTarget: directTarget,
      inDamageStep: lpState.inDamageStep,
      myController: boardState.myController,
    );
  }

  /// 召唤特效：等待卡图最多 1.5s；卡组卡图已在等候室预热，命中缓存通常
  /// 很快完成；对手首次出现的卡也留足网络/解码时间，超时才按无图入队。
  Future<void> _enqueueSummon(SummonEffectEvent event) async {
    final generation = _summonGeneration;
    void enqueue(ui.Image? cached) {
      if (generation != _summonGeneration) return;
      final spec = summonSpecForEvent(
        event,
        position: worldPositionForZoneKey(event.zoneKey) ?? Vector2.zero(),
        cachedImage: cached,
      );
      summonDriver.enqueue(spec);
    }

    if (event.code <= 0) {
      enqueue(null);
      return;
    }
    final loadFuture = loadCardImage(event.code);
    try {
      final image = await loadFuture.timeout(
        const Duration(milliseconds: 1500),
      );
      enqueue(image);
      // summonSpecForEvent 会在 enqueue 内 clone 一份自持；
      // 这里释放本次加载返回的克隆。
      image?.dispose();
    } on TimeoutException {
      // 超时后图片仍可能稍后到达；挂一个清理回调避免克隆泄漏。
      unawaited(loadFuture.then((image) => image?.dispose()));
      enqueue(null);
    }
  }

  void _playCardMoveEvent(
    CardMoveEvent event, {
    ChainFailure? chainFailure,
    int? chainSequence,
  }) {
    // 破坏反馈与实际离场同帧触发：连锁暂存的离场只在放行补播时经过这里
    // 一次；普通移动 destroyKind 为 null 不触发。
    // 已被无效的连锁卡已有 BAN + 连锁序号提醒，不再叠加破坏爆发/闪光。
    if (chainFailure == null) _playCardDestroyFeedback(event);
    final fromRect = _cardMoveRectFor(
      event.fromController,
      event.fromLocation,
      event.fromSequence,
    );
    final toRect = _cardMoveRectFor(
      event.toController,
      event.toLocation,
      event.toSequence,
    );
    if (fromRect == null || toRect == null) return;

    final faceUp = cardMoveFaceUp(event, boardState.myController);
    final concealZoneKey = _concealFieldMoveTarget(event);
    final handConceal = _concealHandMoveTarget(event);

    late final CardFlightComponent flight;
    flight = CardFlightComponent(
      codes: [event.code],
      faceUp: faceUp,
      source: fromRect,
      targets: [toRect],
      cardSize: Size(
        DuelFieldLayout.slotWidth * camera.viewfinder.zoom,
        DuelFieldLayout.slotHeight * camera.viewfinder.zoom,
      ),
      perCardDuration: 0.5,
      stagger: 0,
      chainFailure: chainFailure,
      chainSequence: chainSequence,
      // 战斗破坏已有攻击/战斗动效，不再叠加裂纹破坏样式。
      destroyed: event.isDestroyed && !event.isBattleDestroyed,
      onCardArrived: (_) {},
      onAllDone: () {
        moveFlights.remove(flight);
        if (concealZoneKey != null) {
          concealedMoveTargetKeys.remove(concealZoneKey);
          fieldCardsComponent.rebuild();
        }
        handConceal?.call();
      },
    );
    moveFlights.add(flight);
    camera.viewport.add(flight);
  }

  /// 卡片被破坏：全屏闪光 + 源槽位脉冲，按破坏类型区分颜色/强度。
  /// 只由 [_playCardMoveEvent] 调用，保证同一事件只触发一次。
  void _playCardDestroyFeedback(CardMoveEvent event) {
    final feedback = cardDestroyFeedbackFor(event);
    if (feedback == null) return;
    fieldFeedbackComponent.playCardDestroyed(feedback.kind);
    fieldRelationOverlay.flashSlots(
      [
        boardState.fieldCardKey(
          event.fromController,
          event.fromLocation,
          event.fromSequence,
        ),
      ],
      color: feedback.color,
      duration: feedback.slotFlashDuration,
    );
  }

  String? _concealFieldMoveTarget(CardMoveEvent event) {
    if ((event.toLocation & (CARD_ZONE_MZONE | CARD_ZONE_SZONE)) == 0) {
      return null;
    }
    final key = zoneKeyOf(
      event.toController,
      event.toLocation,
      event.toSequence,
    );
    concealedMoveTargetKeys.add(key);
    fieldCardsComponent.rebuild();
    return key;
  }

  void Function()? _concealHandMoveTarget(CardMoveEvent event) {
    if ((event.toLocation & CARD_ZONE_HAND) == 0) return null;
    final isSelf = event.toController == boardState.myController;
    final bar = isSelf ? handFanSelfComponent : handFanOppComponent;
    final indices = bar.concealTrailing(1);
    if (indices.isEmpty) return null;
    return () {
      for (final i in indices) {
        bar.reveal(i);
      }
    };
  }

  Rect? _cardMoveRectFor(int controller, int location, int sequence) {
    final selfController = boardState.myController;
    final isSelf = controller == selfController;
    switch (moveEndpointSource(location)) {
      case MoveEndpointSource.handBar:
        final bar = isSelf ? handFanSelfComponent : handFanOppComponent;
        final codes = isSelf ? boardState.selfHand : boardState.opponentHand;
        // 手牌已少一张（如最后一张发动后离场）时仍给一个手牌栏兜底起点，
        // 保证带着 BAN 的离场飞牌能播出来。
        final index = codes.isEmpty
            ? sequence
            : sequence.clamp(0, codes.length - 1);
        return bar.cardSlotRect(index);
      case MoveEndpointSource.deckSlot:
        return deckSlotWidgetRect(isSelf);
      case MoveEndpointSource.boardSlot:
        final boardPos = boardPosForCardLocation(
          controller: controller,
          location: location,
          sequence: sequence,
          myController: selfController,
        );
        if (boardPos == null) return null;
        final zoom = camera.viewfinder.zoom;
        final center = worldToWidget(
          Vector2(boardPos.dx * columnStretch, boardPos.dy),
        );
        return Rect.fromCenter(
          center: center,
          width: DuelFieldLayout.slotWidth * zoom,
          height: DuelFieldLayout.slotHeight * zoom,
        );
      case MoveEndpointSource.unresolvable:
        return null;
    }
  }
}
