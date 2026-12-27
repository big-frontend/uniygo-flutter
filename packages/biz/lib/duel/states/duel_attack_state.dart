import 'package:flutter/foundation.dart';

import 'duel_effect_events.dart';

/// 攻击会话阶段。
enum AttackPresentationPhase {
  /// 当前没有攻击会话。
  idle,

  /// 已收到 MSG_ATTACK，等待战斗结算/结束。
  declared,

  /// 已收到 MSG_BATTLE，攻守数值已更新。
  battleResolved,

  /// 会话已结束，等待下一次 MSG_ATTACK。
  ended,
}

const _duelAttackStateKeep = Object();

/// 攻击演出会话状态：短生命周期表现事件，不属于棋盘持久事实。
@immutable
class DuelAttackState {
  const DuelAttackState({
    this.attackEventId = 0,
    this.phase = AttackPresentationPhase.idle,
    this.battlePresentation,
    this.attackPresentationEnd,
    this.lastAttackFrom,
    this.lastAttackTo,
  });

  /// 单调递增的攻击会话 id，每次 MSG_ATTACK 加一。
  final int attackEventId;

  /// 当前攻击会话阶段。
  final AttackPresentationPhase phase;

  /// 当前进行中的攻击演出数据；会话结束后置空。
  final BattlePresentation? battlePresentation;

  /// 最近一次攻击演出的结束事件；新 MSG_ATTACK 开启时清空。
  final AttackPresentationEnd? attackPresentationEnd;

  /// 本次攻击方/守方的槽位 key（直接攻击时守方为空）。
  final String? lastAttackFrom;
  final String? lastAttackTo;

  bool get isActive => battlePresentation != null;

  DuelAttackState copyWith({
    int? attackEventId,
    AttackPresentationPhase? phase,
    Object? battlePresentation = _duelAttackStateKeep,
    Object? attackPresentationEnd = _duelAttackStateKeep,
    Object? lastAttackFrom = _duelAttackStateKeep,
    Object? lastAttackTo = _duelAttackStateKeep,
  }) {
    return DuelAttackState(
      attackEventId: attackEventId ?? this.attackEventId,
      phase: phase ?? this.phase,
      battlePresentation: identical(battlePresentation, _duelAttackStateKeep)
          ? this.battlePresentation
          : battlePresentation as BattlePresentation?,
      attackPresentationEnd:
          identical(attackPresentationEnd, _duelAttackStateKeep)
          ? this.attackPresentationEnd
          : attackPresentationEnd as AttackPresentationEnd?,
      lastAttackFrom: identical(lastAttackFrom, _duelAttackStateKeep)
          ? this.lastAttackFrom
          : lastAttackFrom as String?,
      lastAttackTo: identical(lastAttackTo, _duelAttackStateKeep)
          ? this.lastAttackTo
          : lastAttackTo as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DuelAttackState &&
      other.attackEventId == attackEventId &&
      other.phase == phase &&
      other.battlePresentation == battlePresentation &&
      other.attackPresentationEnd == attackPresentationEnd &&
      other.lastAttackFrom == lastAttackFrom &&
      other.lastAttackTo == lastAttackTo;

  @override
  int get hashCode => Object.hash(
    attackEventId,
    phase,
    battlePresentation,
    attackPresentationEnd,
    lastAttackFrom,
    lastAttackTo,
  );

  @override
  String toString() =>
      'DuelAttackState(id=$attackEventId, phase=$phase, '
      'presentation=$battlePresentation, end=$attackPresentationEnd)';
}
