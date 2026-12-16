import 'package:flutter/foundation.dart';

/// 一次 LP 变动事件（伤害/回复/支付/直接变值）。
///
/// 表现层按 [DuelLpState.lpChangeTick] 的 diff 消费，驱动受影响玩家
/// 状态卡旁的锚定 toast。
enum LpChangeKind {
  /// MSG_DAMAGE：效果/战斗伤害。
  damage,

  /// MSG_RECOVER：回复。
  recover,

  /// MSG_PAY_LP_COST：支付生命值代价。
  pay,

  /// MSG_LP_UPDATE：直接变为新值（delta 为新旧差值）。
  set,
}

class LpChangeEvent {
  /// 引擎玩家编号（0/1）。
  final int player;

  /// 带符号变动值（伤害/支付为负，回复为正；set 为新旧差值）。
  final int delta;

  final LpChangeKind kind;

  const LpChangeEvent({
    required this.player,
    required this.delta,
    required this.kind,
  });

  @override
  String toString() => 'LpChangeEvent(player:$player delta:$delta kind:$kind)';
}

/// 双方 LP 与 LP 变动观察：LP 数值、增量事件 id 与最新变更事件。
@immutable
class DuelLpState {
  const DuelLpState({
    this.selfLp = 8000,
    this.opponentLp = 8000,
    this.startLp = 8000,
    this.selfLpDelta = 0,
    this.opponentLpDelta = 0,
    this.selfLpEventId = 0,
    this.opponentLpEventId = 0,
    this.lpChangeEvent,
    this.lpChangeTick = 0,
    this.inDamageStep = false,
  });

  final int selfLp;
  final int opponentLp;
  final int startLp;

  final int selfLpDelta;
  final int opponentLpDelta;
  final int selfLpEventId;
  final int opponentLpEventId;

  /// 最近一次 LP 变动事件与单调 tick（伤害/回复/支付/直接变值）。
  final LpChangeEvent? lpChangeEvent;
  final int lpChangeTick;

  /// 是否处于伤害步骤：驱动攻击冲击波等 LP 变动相关动效。
  final bool inDamageStep;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelLpState &&
        other.selfLp == selfLp &&
        other.opponentLp == opponentLp &&
        other.startLp == startLp &&
        other.selfLpDelta == selfLpDelta &&
        other.opponentLpDelta == opponentLpDelta &&
        other.selfLpEventId == selfLpEventId &&
        other.opponentLpEventId == opponentLpEventId &&
        other.lpChangeEvent == lpChangeEvent &&
        other.lpChangeTick == lpChangeTick &&
        other.inDamageStep == inDamageStep;
  }

  @override
  int get hashCode => Object.hashAll([
    selfLp,
    opponentLp,
    startLp,
    selfLpDelta,
    opponentLpDelta,
    selfLpEventId,
    opponentLpEventId,
    lpChangeEvent,
    lpChangeTick,
    inDamageStep,
  ]);
}

/// `copyWith` 的「未传参」哨兵：区分「没传」与「显式传 null」。
const Object _undefined = Object();

extension DuelLpStateCopy on DuelLpState {
  DuelLpState copyWith({
    int? selfLp,
    int? opponentLp,
    int? startLp,
    int? selfLpDelta,
    int? opponentLpDelta,
    int? selfLpEventId,
    int? opponentLpEventId,
    Object? lpChangeEvent = _undefined,
    int? lpChangeTick,
    bool? inDamageStep,
  }) => DuelLpState(
    selfLp: selfLp ?? this.selfLp,
    opponentLp: opponentLp ?? this.opponentLp,
    startLp: startLp ?? this.startLp,
    selfLpDelta: selfLpDelta ?? this.selfLpDelta,
    opponentLpDelta: opponentLpDelta ?? this.opponentLpDelta,
    selfLpEventId: selfLpEventId ?? this.selfLpEventId,
    opponentLpEventId: opponentLpEventId ?? this.opponentLpEventId,
    lpChangeEvent: identical(lpChangeEvent, _undefined)
        ? this.lpChangeEvent
        : lpChangeEvent as LpChangeEvent?,
    lpChangeTick: lpChangeTick ?? this.lpChangeTick,
    inDamageStep: inDamageStep ?? this.inDamageStep,
  );
}
