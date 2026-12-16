import 'dart:async';
import 'dart:ui' as ui;

import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/util/field_zone_key.dart' show parseZoneKey, zoneKeyOf;
import 'package:cardlive/cardlive.dart';
import 'package:duelink/duelink.dart'
    show CARD_ZONE_HAND, CARD_ZONE_MZONE, CARD_ZONE_SZONE;
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../components/hand_fan/hand_fan_component.dart';
import '../models/flame_field_snapshot.dart';
import '../util/duel_field_layout.dart';
import '../vfx/battle_presentation_component.dart';
import '../vfx/card_flight_component.dart';
import '../vfx/card_move_geometry.dart';
import '../vfx/summon_effect_spec.dart';

/// 抽卡/发牌动画：双方各一条 FIFO 队列 + Flame 飞行动画调度。
///
/// 从 `DuelFieldPage` 收敛而来：队列状态、隐藏下标、播放中标志都属于
/// 表现层节奏，与 Riverpod 无关；页面只负责把 [DrawAnimationEvent] 推入
/// [submitDrawEvent]，并在 HUD 可见性变化时调用 [resumePendingDrawFlights]。
mixin DuelFieldEffectMixin on FlameGame {
  /// 己方（底部）与对方（顶部）手牌栏。
  HandFanComponent? get handFanSelf;
  HandFanComponent? get handFanOpp;

  /// 当前快照（读取 myController 判定事件归属）。
  FlameFieldSnapshot get snapshot;

  /// 外部注入的被动表现组件与坐标/卡图查询（回放层负责编排）。
  BattlePresentationComponent? get battlePresentation;
  SummonQueueDriver? get summonDriver;
  Vector2? worldPositionForZoneKey(String zoneKey);
  Vector2? boardPositionForZoneKey(String zoneKey);
  Offset worldToWidget(Vector2 point);
  ui.Image? getCachedCardImage(int code);
  Future<ui.Image?> loadCardImage(int code);

  /// 卡组槽位屏幕矩形（飞行起点）。
  Rect deckSlotWidgetRect(bool isSelf);

  /// 新对局时取消全部移动飞牌并重建场地。
  void rebuildField();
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
  int _summonGeneration = 0;
  bool _vfxPrimed = false;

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
      event.player == snapshot.myController ? _drawQueueSelf : _drawQueueOpp;

  /// 提交一条抽卡事件：入队、预隐藏目标卡位，必要时开播。
  void submitDrawEvent(DrawAnimationEvent event) {
    final isSelf = event.player == snapshot.myController;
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
    final bar = event.player == snapshot.myController
        ? handFanSelf
        : handFanOpp;
    return bar?.concealTrailing(event.codes.length) ?? const [];
  }

  void playDrawFlight(
    DrawAnimationEvent event,
    List<int> targetIndices,
    VoidCallback onDone,
  ) {
    final isSelf = event.player == snapshot.myController;
    final bar = isSelf ? handFanSelf : handFanOpp;
    if (bar == null || targetIndices.isEmpty) {
      // 兜底：没有可飞的目标（事件被合并/丢弃）时把隐藏的卡全部揭示，
      // 否则这一手牌会永久不可见。
      bar?.revealAll();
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
      rebuildField();
    }
    handFanSelf?.revealAll();
    handFanOpp?.revealAll();
  }

  // ───────────────────────── VFX 回放：由快照驱动被动组件 ─────────────────────────

  /// 场景/热重载重建 VFX 组件后复位事件游标，避免重播历史事件。
  void primeVfxState([FlameFieldSnapshot? initial]) {
    final snap = initial ?? snapshot;
    _lastSummonTick = snap.summonEffectTick;
    _lastCardMoveTick = snap.cardMoveTick;
    _summonGeneration++;
    _vfxPrimed = true;
    syncBattlePresentation(snap);
  }

  /// 外部快照更新后调用：同步战斗表现，并分发抽卡以外的特效事件。
  void syncVfxSnapshot(FlameFieldSnapshot next) {
    if (!_vfxPrimed) {
      primeVfxState(next);
      return;
    }
    syncBattlePresentation(next);
    if (next.summonEffectTick != _lastSummonTick) {
      _lastSummonTick = next.summonEffectTick;
      final event = next.summonEffectEvent;
      if (event != null) unawaited(_enqueueSummon(event));
    }
    if (next.cardMoveTick != _lastCardMoveTick) {
      _lastCardMoveTick = next.cardMoveTick;
      final event = next.cardMoveEvent;
      if (event != null) _playCardMoveEvent(event);
    }
  }

  void syncBattlePresentation(FlameFieldSnapshot next) {
    final component = battlePresentation;
    if (component == null) return;
    final presentation = next.battlePresentation;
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
        final board = boardPositionForZoneKey(presentation.attackerZoneKey);
        if (board != null) {
          final towardTop =
              parseZoneKey(presentation.attackerZoneKey)?.controller ==
              next.myController;
          final targetY = towardTop
              ? -DuelFieldLayout.stY - 72
              : DuelFieldLayout.stY + 72;
          directTarget = Offset(board.x, targetY);
        }
      }
    }
    component.syncState(
      presentation: presentation,
      attacker: attacker,
      defender: defender,
      directTarget: directTarget,
      inDamageStep: next.inDamageStep,
      myController: next.myController,
    );
  }

  /// 召唤特效：命中卡图缓存同步入队；未命中等待最多 350ms 后按无图入队。
  Future<void> _enqueueSummon(SummonEffectEvent event) async {
    final generation = _summonGeneration;
    void enqueue(ui.Image? cached) {
      if (generation != _summonGeneration) return;
      final spec = summonSpecForEvent(
        event,
        position: worldPositionForZoneKey(event.zoneKey) ?? Vector2.zero(),
        cachedImage: cached,
      );
      summonDriver?.enqueue(spec);
    }

    final cached = event.code > 0 ? getCachedCardImage(event.code) : null;
    if (event.code <= 0 || cached != null) {
      enqueue(cached);
      return;
    }
    await loadCardImage(
      event.code,
    ).timeout(const Duration(milliseconds: 350), onTimeout: () => null);
    enqueue(getCachedCardImage(event.code));
  }

  void _playCardMoveEvent(CardMoveEvent event) {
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

    final faceUp = cardMoveFaceUp(event, snapshot.myController);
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
      onCardArrived: (_) {},
      onAllDone: () {
        moveFlights.remove(flight);
        if (concealZoneKey != null) {
          concealedMoveTargetKeys.remove(concealZoneKey);
          rebuildField();
        }
        handConceal?.call();
      },
    );
    moveFlights.add(flight);
    camera.viewport.add(flight);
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
    rebuildField();
    return key;
  }

  void Function()? _concealHandMoveTarget(CardMoveEvent event) {
    if ((event.toLocation & CARD_ZONE_HAND) == 0) return null;
    final isSelf = event.toController == snapshot.myController;
    final bar = isSelf ? handFanSelf : handFanOpp;
    if (bar == null) return null;
    final indices = bar.concealTrailing(1);
    if (indices.isEmpty) return null;
    return () {
      for (final i in indices) {
        bar.reveal(i);
      }
    };
  }

  Rect? _cardMoveRectFor(int controller, int location, int sequence) {
    final myController = snapshot.myController;
    final isSelf = controller == myController;
    switch (moveEndpointSource(location)) {
      case MoveEndpointSource.handBar:
        final bar = isSelf ? handFanSelf : handFanOpp;
        if (bar == null) return null;
        final hand = isSelf ? snapshot.selfHand : snapshot.oppHand;
        if (hand.codes.isEmpty) return null;
        final index = sequence.clamp(0, hand.codes.length - 1);
        return bar.cardSlotRect(index);
      case MoveEndpointSource.deckSlot:
        return deckSlotWidgetRect(isSelf);
      case MoveEndpointSource.boardSlot:
        final boardPos = boardPosForCardLocation(
          controller: controller,
          location: location,
          sequence: sequence,
          myController: myController,
        );
        if (boardPos == null) return null;
        final zoom = camera.viewfinder.zoom;
        final center = worldToWidget(Vector2(boardPos.dx, boardPos.dy));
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
