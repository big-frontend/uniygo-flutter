import 'package:duelink/duelink.dart';
import 'package:flutter/foundation.dart';

/// 一次 LP 变动事件（伤害/回复/支付/直接变值）。
///
/// DuelFieldState 以 `lpChangeTick + lpChangeEvent` 形式承载（与
/// cardMoveEvent 同构：同帧多条只保留最新一条），表现层按 tick diff
/// 消费，驱动受影响玩家状态卡旁的锚定 toast。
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
  String toString() =>
      'LpChangeEvent(player:$player delta:$delta kind:$kind)';
}

/// 双方状态与回合信息：LP、阶段、计时、等待态、对局结果。
///
/// 从 `DuelFieldState` 拆出。LP 变动事件（[lpChangeEvent] 等）按
/// 「同一份事实的派生观察」与 LP 本体放在一起，避免 handler 跨 provider 写。
@immutable
class DuelStatusState {
  const DuelStatusState({
    this.selfLp = 8000,
    this.opponentLp = 8000,
    this.startLp = 8000,
    this.currentPlayer = 0,
    this.waitingForOpponent = false,
    this.phase = DuelPhase.idle,
    this.turnCount = 0,
    this.selfTimeLeft = 0,
    this.opponentTimeLeft = 0,
    this.selfLpDelta = 0,
    this.opponentLpDelta = 0,
    this.selfLpEventId = 0,
    this.opponentLpEventId = 0,
    this.lpChangeEvent,
    this.lpChangeTick = 0,
    this.players = const [],
    this.duelResult,
  });

  final int selfLp;
  final int opponentLp;
  final int startLp;
  final int currentPlayer;
  final bool waitingForOpponent;
  final DuelPhase phase;
  final int turnCount;
  final int selfTimeLeft;
  final int opponentTimeLeft;

  final int selfLpDelta;
  final int opponentLpDelta;
  final int selfLpEventId;
  final int opponentLpEventId;

  /// 最近一次 LP 变动事件与单调 tick（伤害/回复/支付/直接变值）。
  final LpChangeEvent? lpChangeEvent;
  final int lpChangeTick;

  /// 玩家名解析所需的房间玩家列表。
  final List<PlayerInfo> players;

  final Map<String, Object?>? duelResult;

  /// 字段级判等：List 按实例判等。
  ///
  /// 本状态一律经 copyWith 生成新快照、未改动的集合复用同一实例，
  /// 因此实例判等等价于「内容未变」：内容真变了必然换新实例，不会漏通知。
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelStatusState &&
        other.selfLp == selfLp &&
        other.opponentLp == opponentLp &&
        other.startLp == startLp &&
        other.currentPlayer == currentPlayer &&
        other.waitingForOpponent == waitingForOpponent &&
        other.phase == phase &&
        other.turnCount == turnCount &&
        other.selfTimeLeft == selfTimeLeft &&
        other.opponentTimeLeft == opponentTimeLeft &&
        other.selfLpDelta == selfLpDelta &&
        other.opponentLpDelta == opponentLpDelta &&
        other.selfLpEventId == selfLpEventId &&
        other.opponentLpEventId == opponentLpEventId &&
        other.lpChangeEvent == lpChangeEvent &&
        other.lpChangeTick == lpChangeTick &&
        other.players == players &&
        other.duelResult == duelResult;
  }

  @override
  int get hashCode => Object.hashAll([
    selfLp,
    opponentLp,
    startLp,
    currentPlayer,
    waitingForOpponent,
    phase,
    turnCount,
    selfTimeLeft,
    opponentTimeLeft,
    selfLpDelta,
    opponentLpDelta,
    selfLpEventId,
    opponentLpEventId,
    lpChangeEvent,
    lpChangeTick,
    players,
    duelResult,
  ]);
}

/// `copyWith` 的「未传参」哨兵：区分「没传」与「显式传 null」。
const Object _undefined = Object();

extension DuelStatusStateCopy on DuelStatusState {
  DuelStatusState copyWith({
    int? selfLp,
    int? opponentLp,
    int? startLp,
    int? currentPlayer,
    bool? waitingForOpponent,
    DuelPhase? phase,
    int? turnCount,
    int? selfTimeLeft,
    int? opponentTimeLeft,
    int? selfLpDelta,
    int? opponentLpDelta,
    int? selfLpEventId,
    int? opponentLpEventId,
    Object? lpChangeEvent = _undefined,
    int? lpChangeTick,
    List<PlayerInfo>? players,
    Object? duelResult = _undefined,
  }) => DuelStatusState(
    selfLp: selfLp ?? this.selfLp,
    opponentLp: opponentLp ?? this.opponentLp,
    startLp: startLp ?? this.startLp,
    currentPlayer: currentPlayer ?? this.currentPlayer,
    waitingForOpponent: waitingForOpponent ?? this.waitingForOpponent,
    phase: phase ?? this.phase,
    turnCount: turnCount ?? this.turnCount,
    selfTimeLeft: selfTimeLeft ?? this.selfTimeLeft,
    opponentTimeLeft: opponentTimeLeft ?? this.opponentTimeLeft,
    selfLpDelta: selfLpDelta ?? this.selfLpDelta,
    opponentLpDelta: opponentLpDelta ?? this.opponentLpDelta,
    selfLpEventId: selfLpEventId ?? this.selfLpEventId,
    opponentLpEventId: opponentLpEventId ?? this.opponentLpEventId,
    lpChangeEvent: identical(lpChangeEvent, _undefined)
        ? this.lpChangeEvent
        : lpChangeEvent as LpChangeEvent?,
    lpChangeTick: lpChangeTick ?? this.lpChangeTick,
    players: players ?? this.players,
    duelResult: identical(duelResult, _undefined)
        ? this.duelResult
        : duelResult as Map<String, Object?>?,
  );
}
