import 'room_options.dart';
import 'player.dart';

/// 房间生命周期状态机。
///
/// 每个状态实例携带该阶段相关的字段，[players] 和 [observerCount]
/// 在整个加入房间后的所有状态间持续追踪。
///
/// ```text
/// NotJoined → Joined → InLobby(准备/未准备，踢人、切换角色) →
/// → StartDuel(点击开始决斗) → SelectingHand → HandResult → SelectingTurn
///  → InDuel →        DuelEnded → SideDecking
///      ↑___________________↓
/// ```

sealed class RoomStage {
  /// 房间内玩家列表（含座位号和准备状态）。
  final List<PlayerInfo> players;
  /// 当前观战人数。
  final int observerCount;

  const RoomStage({this.players = const [], this.observerCount = 0});
}

// ─── 具体状态 ───────────────────────────────────────────

/// 未加入房间（初始状态）。
///
/// 触发条件：构造 / disconnect 后重置。
class RoomNotJoined extends RoomStage {
  const RoomNotJoined() : super();
  @override String toString() => 'RoomNotJoined';
}
/// 已加入房间。
class RoomJoined extends RoomStage {
  const RoomJoined({super.players = const [], super.observerCount = 0});
  @override String toString() => 'RoomJoined';
}

/// 在等待大厅中。
///
/// 触发条件：收到 [STOC_JOIN_GAME] + [STOC_TYPE_CHANGE]。
class RoomInLobby extends RoomStage {
  /// 自身玩家类型。
  final PlayerType selfType;
  /// 是否为房主。
  final bool isHost;
  /// 房间配置参数（[STOC_JOIN_GAME] payload）。
  final RoomOptions options;

  const RoomInLobby({
    super.players = const [],
    super.observerCount = 0,
    required this.selfType,
    required this.isHost,
    required this.options,
  });

  @override String toString() => 'RoomInLobby(self:$selfType host:$isHost) ${options} ${players} obs:$observerCount';
}

/// 决斗开始。
///
class RoomStartDuel extends RoomStage {
  const RoomStartDuel({
    super.players = const [],
    super.observerCount = 0,
  });

  @override String toString() => 'RoomStartDuel';
}
/// 猜拳阶段 — 等待玩家选择剪刀/石头/布。
///
/// 触发条件：收到 [STOC_SELECT_HAND]。
class RoomSelectingHand extends RoomStage {
  const RoomSelectingHand({
    super.players = const [],
    super.observerCount = 0,
  });

  @override String toString() => 'RoomSelectingHand';
}
/// 猜拳结果阶段
///
class RoomHandResult extends RoomStage {
  /// 我方的猜拳结果 (1=SCISSORS, 2=ROCK, 3=PAPER)。
  final int myHand;
  /// 对方的猜拳结果。
  final int opponentHand;

  const RoomHandResult({
    super.players = const [],
    super.observerCount = 0,
    required this.myHand,
    required this.opponentHand,
  });

  @override String toString() => 'RoomHandResult(me:$myHand op:$opponentHand)';
}

/// 我方猜拳胜出 选先后攻阶段(选择先后手/行动顺序)。
///
/// 触发条件：收到 [STOC_SELECT_TP]，
/// [myHand] / [opponentHand] 来自上一轮的 [STOC_HAND_RESULT]。
class RoomSelectingTurn extends RoomStage {
  const RoomSelectingTurn({
    super.players = const [],
    super.observerCount = 0,
  });

  @override String toString() => 'RoomSelectingTurn';
}

/// 决斗准备完毕（先后攻已确定，等待正式开始）。
///
/// 触发条件：收到 [MSG_START]。
class RoomInDuel extends RoomStage {
  /// 是否先攻。
  final bool isFirstTurn;

  const RoomInDuel({
    super.players = const [],
    super.observerCount = 0,
    required this.isFirstTurn,
  });

  @override String toString() => 'RoomInDuel(first:$isFirstTurn)';
}

/// 决斗结束。
///
/// 触发条件：收到 [STOC_DUEL_END]。
class RoomDuelEnded extends RoomStage {
  const RoomDuelEnded({
    super.players = const [],
    super.observerCount = 0,
  });

  @override String toString() => 'RoomDuelEnded';
}

/// 换备阶段（三局两胜模式中局间换 Side Deck）。
///
/// 触发条件：收到 [STOC_CHANGE_SIDE]。
class RoomSideDecking extends RoomStage {
  /// 本方换备通过校验。此时仍需等待双方完成并进入选先或下一局。
  final bool submissionAccepted;

  const RoomSideDecking({
    this.submissionAccepted = false,
    super.players = const [],
    super.observerCount = 0,
  });

  @override String toString() => 'RoomSideDecking';
}

/// 连接中断（对局中/房间里 socket 被服务端关闭或网络重置）。
///
/// 与 [RoomNotJoined] 的区别：
/// - 玩家主动离房（[IDuelService.disconnect]）仍然映射到 [RoomNotJoined]，
///   页面按原逻辑导航回首页；
/// - 服务端关闭连接 / 网络断开这类**非预期**断开落在这里，房间状态不清空，
///   页面据此提供「重连 / 返回首页」两个出口，而不是把整个房间当作已退出。
///
/// 之所以要单独一个态：ygopro 协议里 socket 就是会话，任何一次 TCP 关闭
/// 都会被误读成「玩家离房」；没有中间态时，超时踢人/网络抖动 = 房间消失。
class RoomDisconnected extends RoomStage {
  /// 断线原因（socket 错误文本 / 服务端关闭连接）。
  final String reason;

  /// 断线前所处的阶段：用于判断「是否对局中被断开」。
  final RoomStage lastStage;

  const RoomDisconnected({
    super.players = const [],
    super.observerCount = 0,
    required this.reason,
    required this.lastStage,
  });

  /// 断线时是否正在对局（含决斗结束但结算未展示）。
  bool get wasInDuel =>
      lastStage is RoomInDuel ||
      lastStage is RoomStartDuel ||
      lastStage is RoomDuelEnded;

  @override
  String toString() => 'RoomDisconnected($reason, was:${lastStage.runtimeType})';
}

class RoomError extends RoomStage {
  /// 错误信息。
  final String message;
  const RoomError({
    super.players = const [],
    super.observerCount = 0,
    required this.message,
  });
  @override String toString() => 'RoomError(message:$message)';
}
