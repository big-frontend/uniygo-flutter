import 'package:duelink/duelink.dart';
import 'package:flutter/foundation.dart';

export 'duel_lp_state.dart';

/// 双方状态与回合信息：阶段、计时、玩家列表与对局结果。
///
/// LP 数值及 LP 变动事件已抽离到 [DuelLpState]，由 `duelLpProvider` 持有。
@immutable
class DuelStatusState {
  const DuelStatusState({
    this.currentPlayer = 0,
    this.phase = DuelPhase.idle,
    this.turnCount = 0,
    this.selfTimeLeft = 0,
    this.opponentTimeLeft = 0,
    this.players = const [],
    this.duelResult,
    this.tagSwapTick = 0,
    this.tagSwapPlayer = 0,
    this.matchKillTick = 0,
    this.matchKillValue = 0,
  });

  final int currentPlayer;
  final DuelPhase phase;
  final int turnCount;
  final int selfTimeLeft;
  final int opponentTimeLeft;

  /// 玩家名解析所需的房间玩家列表。
  final List<PlayerInfo> players;

  final Map<String, Object?>? duelResult;

  /// MSG_TAG_SWAP：Tag 换人的生命周期动效信号（手牌重排 + 卡组顶公开）。
  final int tagSwapTick;
  final int tagSwapPlayer;

  /// MSG_MATCH_KILL：对局被服务器终止（value 为原因码）的生命周期动效信号。
  final int matchKillTick;
  final int matchKillValue;

  /// 字段级判等：List 按实例判等。
  ///
  /// 本状态一律经 copyWith 生成新快照、未改动的集合复用同一实例，
  /// 因此实例判等等价于「内容未变」：内容真变了必然换新实例，不会漏通知。
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelStatusState &&
        other.currentPlayer == currentPlayer &&
        other.phase == phase &&
        other.turnCount == turnCount &&
        other.selfTimeLeft == selfTimeLeft &&
        other.opponentTimeLeft == opponentTimeLeft &&
        other.players == players &&
        other.duelResult == duelResult &&
        other.tagSwapTick == tagSwapTick &&
        other.tagSwapPlayer == tagSwapPlayer &&
        other.matchKillTick == matchKillTick &&
        other.matchKillValue == matchKillValue;
  }

  @override
  int get hashCode => Object.hashAll([
    currentPlayer,
    phase,
    turnCount,
    selfTimeLeft,
    opponentTimeLeft,
    players,
    duelResult,
    tagSwapTick,
    tagSwapPlayer,
    matchKillTick,
    matchKillValue,
  ]);
}

/// `copyWith` 的「未传参」哨兵：区分「没传」与「显式传 null」。
const Object _undefined = Object();

extension DuelStatusStateCopy on DuelStatusState {
  DuelStatusState copyWith({
    int? currentPlayer,
    DuelPhase? phase,
    int? turnCount,
    int? selfTimeLeft,
    int? opponentTimeLeft,
    List<PlayerInfo>? players,
    Object? duelResult = _undefined,
    int? tagSwapTick,
    int? tagSwapPlayer,
    int? matchKillTick,
    int? matchKillValue,
  }) => DuelStatusState(
    currentPlayer: currentPlayer ?? this.currentPlayer,
    phase: phase ?? this.phase,
    turnCount: turnCount ?? this.turnCount,
    selfTimeLeft: selfTimeLeft ?? this.selfTimeLeft,
    opponentTimeLeft: opponentTimeLeft ?? this.opponentTimeLeft,
    players: players ?? this.players,
    duelResult: identical(duelResult, _undefined)
        ? this.duelResult
        : duelResult as Map<String, Object?>?,
    tagSwapTick: tagSwapTick ?? this.tagSwapTick,
    tagSwapPlayer: tagSwapPlayer ?? this.tagSwapPlayer,
    matchKillTick: matchKillTick ?? this.matchKillTick,
    matchKillValue: matchKillValue ?? this.matchKillValue,
  );
}
