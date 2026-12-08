import 'package:biz/duel/states/duel_effect_state.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../components/hand_bar/hand_bar_component.dart';
import '../fx/card_flight_component.dart';
import '../models/flame_field_snapshot.dart';

/// 抽卡/发牌动画：双方各一条 FIFO 队列 + Flame 飞行动画调度。
///
/// 从 `DuelFieldPage` 收敛而来：队列状态、隐藏下标、播放中标志都属于
/// 表现层节奏，与 Riverpod 无关；页面只负责把 [DrawAnimationEvent] 推入
/// [submitDrawEvent]，并在 HUD 可见性变化时调用 [resumePendingDrawFlights]。
mixin DuelFieldEffectMixin on FlameGame {
  /// 己方（底部）与对方（顶部）手牌栏。
  HandBarComponent? get selfHandBar;
  HandBarComponent? get oppHandBar;

  /// 当前快照（读取 myController 判定事件归属）。
  FlameFieldSnapshot get snapshot;

  /// 卡组槽位屏幕矩形（飞行起点）。
  Rect deckSlotWidgetRect(bool isSelf);

  /// 新对局时取消全部移动飞牌并重建场地。
  void rebuildField();
  void resetCameraTransform();

  /// 抽卡飞行动画注册表（新对局统一清除）。
  final Set<CardFlightComponent> _flights = {};

  /// 移动飞牌注册表（CardMoveAnimator 读写）。
  final Set<CardFlightComponent> moveFlights = {};

  /// 移动飞牌期间隐藏的目标槽位 key（controller_zone_sequence）。
  final Set<String> concealedMoveTargetKeys = {};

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
    final bar = event.player == snapshot.myController ? selfHandBar : oppHandBar;
    return bar?.concealTrailing(event.codes.length) ?? const [];
  }

  void playDrawFlight(
    DrawAnimationEvent event,
    List<int> targetIndices,
    VoidCallback onDone,
  ) {
    final isSelf = event.player == snapshot.myController;
    final bar = isSelf ? selfHandBar : oppHandBar;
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
    selfHandBar?.revealAll();
    oppHandBar?.revealAll();
  }
}
