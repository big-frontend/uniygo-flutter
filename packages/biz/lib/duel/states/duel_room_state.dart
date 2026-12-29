import 'package:resource_data/ygo_data.dart';

import 'package:duelink/duelink.dart' hide CardInfo;

/// 卡组解析结果：主卡/额外/副卡的卡信息列表。
typedef ResolvedDeck = ({
  List<CardInfo> main,
  List<CardInfo> extra,
  List<CardInfo> side,
});

/// 最近一次提交给服务器的卡组构成（卡码列表）。
///
/// match 模式（三局两胜）局间换备时作为数量基准：
/// 换备后主/额/副各分区数量必须与提交时一致。
typedef SubmittedDeck = ({List<int> main, List<int> extra, List<int> side});

/// 换备编辑的卡组分区。
enum SidingZone { main, extra, side }

/// RoomNotJoined 到达时是否「停留展示结算」而不自动离房导航。
///
/// 背景：AI 对决的本地服务端在决斗结束（MSG_WIN → STOC_DUEL_END）后
/// 立即关闭连接，RoomDuelEnded → RoomNotJoined 紧跟到达；若照常规
/// 自动离房，结算弹窗（room1 DuelResultPage / room3 DuelResultOverlay）
/// 根本来不及展示。此时停留在房间页，由结算弹窗的「返回首页」按钮
/// 再触发离房导航（leaveRoomAfterNotJoined 幂等：已断开时仅补导航）。
///
/// 仅限从 RoomDuelEnded 直接断开且本局已有结果（MSG_WIN 已下发）：
/// 换备阶段（RoomSideDecking）断开仍自动离房——该阶段结算弹窗可能
/// 已被「进入换备阶段」关闭，停留会卡死页面。
bool shouldHoldForDuelResult({
  required RoomStage? prev,
  required RoomStage next,
  required bool hasDuelResult,
}) {
  if (!hasDuelResult || prev is! RoomDuelEnded) return false;
  // 断线现在落在 RoomDisconnected（主动离房仍是 RoomNotJoined），
  // 两种都要走「停留展示结算」，否则 AI 房打完即断的结算会被吞掉。
  return next is RoomNotJoined || next is RoomDisconnected;
}

/// 断连/被踢时是否应「页面内弹窗提醒」而不是静默自动离房。
///
/// 与 [shouldHoldForDuelResult] 互补——房间页 stage 监听的三种出口：
/// 1. 主动退出（isLeaving）：leaveRoomAfterNotJoined 已在跑，直接导航；
/// 2. 出结算即断连（shouldHoldForDuelResult）：停留展示结算弹窗；
/// 3. 其余意外断开（本函数 true）：停留并弹「连接已断开」提醒，
///    由用户点击「返回首页」再走离房导航——对局中断不再静默丢回首页。
bool shouldPromptDisconnect({
  required RoomStage? prev,
  required RoomStage next,
  required bool isLeaving,
  required bool hasDuelResult,
}) {
  if (prev is RoomNotJoined) return false;
  // 非预期断开有两种落点：主动离房/被踢仍是 RoomNotJoined，
  // 服务端关闭连接/网络重置则是 RoomDisconnected。
  if (next is! RoomNotJoined && next is! RoomDisconnected) return false;
  if (isLeaving) return false;
  return !shouldHoldForDuelResult(
    prev: prev,
    next: next,
    hasDuelResult: hasDuelResult,
  );
}

/// 房间页不可变状态快照。
///
/// 房间阶段/玩家列表等均由服务端事件整体替换，适合不可变建模；
/// 修改一律走 [DuelRoomNotifier] 的方法。
class DuelRoomState {
  const DuelRoomState({
    this.stage = const RoomNotJoined(),
    this.selfType = PlayerType.unknown,
    this.isHost = false,
    this.players = const [],
    this.observerCount = 0,
    this.myHandResult,
    this.opponentHandResult,
    this.isFirstTurn,
    this.roomOptions,
    this.roomId,
    this.roomName,
    this.selectedDeckName,
    this.availableDecks = const [],
    this.invalidationDeckResult,
    this.invalidationCardCount,
    this.submittedDeck,
    this.sidingDeck,
    this.sidingBaseline,
    this.sidingSnapshot,
    this.sidingSubmitted = false,
    this.sidingInitFailed = false,
    this.myMatchWins = 0,
    this.opponentMatchWins = 0,
    this.matchDraws = 0,
    this.sidingStartedAt,
    this.errorMessage,
  });

  final RoomStage stage;
  final PlayerType selfType;
  final String? selectedDeckName;
  final bool isHost;
  final bool? isFirstTurn;
  final List<PlayerInfo> players;
  final int observerCount;
  final int? myHandResult;
  final int? opponentHandResult;
  final RoomOptions? roomOptions;

  /// 建房/进房时生成的房间邀码（只有带邀码的房间才有，如 MyCard 私密房）；
  /// 公开房/匹配/练习没有则保持 null，等待室据此隐藏邀请入口。
  final String? roomId;

  /// 建房/进房携带的房间名（等待室顶栏展示）。
  final String? roomName;

  final List<DeckInfo> availableDecks;

  /// 卡组校验结果（null=未校验/不校验，空列表=通过）。
  final List<String>? invalidationDeckResult;

  /// 禁限/同名规则下需要移除的不合规卡牌张数（null=未校验/不校验）。
  final int? invalidationCardCount;

  /// 最近一次提交的卡组构成（准备时提交，换备确认后用新构成替换）。
  ///
  /// 换备的数量基准；为 null 表示尚未提交过卡组
  /// （此时进入换备阶段会回退到当前所选卡组的构成）。
  final SubmittedDeck? submittedDeck;

  /// 正在编辑的换备构成（仅 RoomSideDecking 阶段非 null）。
  final ResolvedDeck? sidingDeck;

  /// 本次换备的基准构成（进入换备阶段时初始化，仅该阶段非 null）。
  final ResolvedDeck? sidingBaseline;

  /// 已提交的卡组快照（本次换备 `confirmSiding` 成功后写入）。
  ///
  /// 与 [sidingDeck] 的区别：[sidingDeck] 是「正在编辑的草稿」，提交后
  /// 玩家仍可继续拖动，本字段冻结的是**服务端已收到的那一份**。等待对手
  /// 界面用它展示「换备后卡组」（＋换入 / －换出），草稿再变也不会影响。
  /// 为 null 表示本次换备还没有成功提交过。
  final ResolvedDeck? sidingSnapshot;

  /// 本次换备是否已成功提交（等待对手期间为 true）。
  ///
  /// 提交失败、或提交后又改动草稿时会置回 false，界面据此在
  /// 「编辑卡组」与「等待对手」两种形态间切换。
  final bool sidingSubmitted;

  /// 换备数据初始化是否失败（仅 RoomSideDecking 阶段有意义）。
  ///
  /// 与 [errorMessage] 的区别：errorMessage 会被页面 SnackBar 消费后
  /// 清除，无法作为持久失败状态；该标志保持到重试成功或离开换备阶段，
  /// 供换备面板展示失败文案与重试入口。
  final bool sidingInitFailed;

  /// 本场 match 中我方已赢下的局数（换备页 / 场地页 / 结算页的比分来源）。
  ///
  /// **为什么客户端自己数**：YGOPro 协议只有单局粒度——`MSG_WIN` 给出
  /// `winPlayer`（0/1，平局为 PLAYER_NONE），但从不汇总「本场已赢几局」。
  /// 服务端的 match 胜负判定不回传给客户端，客户端只能自己累计。
  ///
  /// 累计入口是 [DuelRoomNotifier.recordMatchResult]，由房间页在
  /// `duelStatusProvider.duelResult` 首次出现时调用一次（换备阶段结算页
  /// 关闭、下一局开始前完成）。
  ///
  /// 已知偏差：断线重连后本机状态从零开始，看不到断线前已打的局。这是
  /// 协议层面的信息缺失，无法弥补；UI 上的 `GAME n / 3` 因此可能偏小。
  final int myMatchWins;

  /// 本场 match 中对手已赢下的局数。见 [myMatchWins]。
  final int opponentMatchWins;

  /// 本场 match 中的平局数（`MSG_WIN` 的 winPlayer 为 PLAYER_NONE）。
  final int matchDraws;

  /// 换备阶段开始的本机时刻（本地计时基准，仅 [RoomSideDecking] 非 null）。
  ///
  /// 服务端**不下发**换备时限：等待太久会被服务端直接断开 socket（房间
  /// 随之关闭），所以客户端只能自己倒计时提醒玩家。基准取「进入换备阶段
  /// 的那一刻」，`SideDeckingPage3D` 据此渲染倒计时。
  final DateTime? sidingStartedAt;

  final String? errorMessage;

  static const _sentinel = Object();

  DuelRoomState copyWith({
    RoomStage? stage,
    PlayerType? selfType,
    bool? isHost,
    List<PlayerInfo>? players,
    int? observerCount,
    Object? myHandResult = _sentinel,
    Object? opponentHandResult = _sentinel,
    Object? isFirstTurn = _sentinel,
    Object? roomOptions = _sentinel,
    Object? roomId = _sentinel,
    Object? roomName = _sentinel,
    Object? selectedDeckName = _sentinel,
    List<DeckInfo>? availableDecks,
    Object? invalidationDeckResult = _sentinel,
    Object? invalidationCardCount = _sentinel,
    Object? submittedDeck = _sentinel,
    Object? sidingDeck = _sentinel,
    Object? sidingBaseline = _sentinel,
    Object? sidingSnapshot = _sentinel,
    bool? sidingSubmitted,
    bool? sidingInitFailed,
    int? myMatchWins,
    int? opponentMatchWins,
    int? matchDraws,
    Object? sidingStartedAt = _sentinel,
    Object? errorMessage = _sentinel,
  }) {
    return DuelRoomState(
      stage: stage ?? this.stage,
      selfType: selfType ?? this.selfType,
      isHost: isHost ?? this.isHost,
      players: players ?? this.players,
      observerCount: observerCount ?? this.observerCount,
      myHandResult: identical(myHandResult, _sentinel)
          ? this.myHandResult
          : myHandResult as int?,
      opponentHandResult: identical(opponentHandResult, _sentinel)
          ? this.opponentHandResult
          : opponentHandResult as int?,
      isFirstTurn: identical(isFirstTurn, _sentinel)
          ? this.isFirstTurn
          : isFirstTurn as bool?,
      roomOptions: identical(roomOptions, _sentinel)
          ? this.roomOptions
          : roomOptions as RoomOptions?,
      selectedDeckName: identical(selectedDeckName, _sentinel)
          ? this.selectedDeckName
          : selectedDeckName as String?,
      availableDecks: availableDecks ?? this.availableDecks,
      invalidationDeckResult: identical(invalidationDeckResult, _sentinel)
          ? this.invalidationDeckResult
          : invalidationDeckResult as List<String>?,
      invalidationCardCount: identical(invalidationCardCount, _sentinel)
          ? this.invalidationCardCount
          : invalidationCardCount as int?,
      submittedDeck: identical(submittedDeck, _sentinel)
          ? this.submittedDeck
          : submittedDeck as SubmittedDeck?,
      sidingDeck: identical(sidingDeck, _sentinel)
          ? this.sidingDeck
          : sidingDeck as ResolvedDeck?,
      sidingBaseline: identical(sidingBaseline, _sentinel)
          ? this.sidingBaseline
          : sidingBaseline as ResolvedDeck?,
      sidingSnapshot: identical(sidingSnapshot, _sentinel)
          ? this.sidingSnapshot
          : sidingSnapshot as ResolvedDeck?,
      sidingSubmitted: sidingSubmitted ?? this.sidingSubmitted,
      sidingInitFailed: sidingInitFailed ?? this.sidingInitFailed,
      myMatchWins: myMatchWins ?? this.myMatchWins,
      opponentMatchWins: opponentMatchWins ?? this.opponentMatchWins,
      matchDraws: matchDraws ?? this.matchDraws,
      sidingStartedAt: identical(sidingStartedAt, _sentinel)
          ? this.sidingStartedAt
          : sidingStartedAt as DateTime?,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }

  /// 服务器恢复未完成的 AI 对局时，保留原对手，等待玩家用原卡组准备。
  bool get shouldAutoCallAi =>
      stage is RoomInLobby &&
      submittedDeck == null &&
      selfType.isDuelist &&
      !players.any((p) => p.pos >= 0 && p.pos <= 3 && p.pos != selfType.slot);

  PlayerInfo? get selfPlayer {
    final mySlotVal = selfType.slot;
    final myPlayer = players.firstWhere(
      (p) => p.pos == mySlotVal,
      orElse: () => PlayerInfo(name: '', pos: PlayerType.unknown.slot),
    );
    return myPlayer;
  }

  /// 当前自己对应的决斗位是否已经准备。
  bool get isSelfReady {
    final mySlot = selfType.slot;
    // 决斗位 0-3（tag 模式含 2/3 号位）；observer(7)/unknown(-1) 不算。
    if (mySlot < 0 || mySlot > 3) {
      return false;
    }
    return players.where((p) => p.pos == selfType.slot).any((p) => p.ready);
  }

  /// 当前房间中双方玩家是否都已经准备。
  ///
  /// 必须全部决斗位都有人就绪才算「全部就绪」：单局/比赛为 pos0+pos1，
  /// tag（双打）为 pos0-3 四座。旧实现只看 `players.length >= 2`，
  /// tag 模式下来了两个同队座位（如 pos0+pos2）也会误判为可以开局。
  bool get isAllReady {
    final requiredSeats = roomOptions?.mode == RoomMode.tag
        ? const [0, 1, 2, 3]
        : const [0, 1];
    for (final seat in requiredSeats) {
      if (players.every((p) => p.pos != seat)) {
        return false; // 决斗位空缺
      }
    }
    for (final p in players) {
      if (requiredSeats.contains(p.pos) && !p.ready) {
        return false;
      }
    }
    return true;
  }

  // ─── 换备（match 模式局间换 Side Deck）───────────────

  /// 换备编辑中的主卡组（非换备阶段为 null）。
  List<CardInfo>? get sidingMain => sidingDeck?.main;

  /// 换备编辑中的额外卡组（非换备阶段为 null）。
  List<CardInfo>? get sidingExtra => sidingDeck?.extra;

  /// 换备编辑中的副卡组（非换备阶段为 null）。
  List<CardInfo>? get sidingSide => sidingDeck?.side;

  /// 当前换备构成各分区数量是否与基准一致（一致才允许提交）。
  bool get isSidingCountsValid {
    final siding = sidingDeck;
    final baseline = sidingBaseline;
    if (siding == null || baseline == null) return false;
    return siding.main.length == baseline.main.length &&
        siding.extra.length == baseline.extra.length &&
        siding.side.length == baseline.side.length;
  }

  /// 换牌清单：相对基准的换入 / 换出卡码统计。
  ///
  /// 语义：主卡组与额外卡组合起来算「出战区」。相对基准，出战区少掉的
  /// 卡就是被换出的（进了副卡组），多出来的就是从副卡组换入的。按卡码
  /// 聚合（同一张换两张只出现一行 `×2`）。
  ///
  /// 顺序稳定：换入按当前副卡组出现顺序，换出按基准主卡组 → 额外卡组
  /// 顺序——跟「你从副卡组拿了什么、又把什么放回去」的思考顺序一致。
  ({
    List<({int code, int count})> inCards,
    List<({int code, int count})> outCards,
  })
  get sidingSwapList {
    final current = sidingDeck;
    final baseline = sidingBaseline;
    if (current == null || baseline == null) {
      return (inCards: const [], outCards: const []);
    }

    /// 出战区（主 + 额外）按卡码计数。
    Map<int, int> countBattle(ResolvedDeck deck) {
      final m = <int, int>{};
      for (final c in deck.main) {
        m[c.code] = (m[c.code] ?? 0) + 1;
      }
      for (final c in deck.extra) {
        m[c.code] = (m[c.code] ?? 0) + 1;
      }
      return m;
    }

    final cur = countBattle(current);
    final base = countBattle(baseline);

    // 换入 / 换出的「卡码 → 张数」差值表。
    final delta = <int, int>{};
    for (final code in {...cur.keys, ...base.keys}) {
      final d = (cur[code] ?? 0) - (base[code] ?? 0);
      if (d != 0) delta[code] = d;
    }
    if (delta.isEmpty) {
      return (inCards: const [], outCards: const []);
    }

    // 换入：出战区多出来的。按副卡组当前顺序输出，保证与右侧副卡组
    // 列表的阅读顺序一致。
    final inCards = <({int code, int count})>[];
    final emitted = <int>{};
    for (final c in current.side) {
      if (!emitted.contains(c.code) && (delta[c.code] ?? 0) > 0) {
        emitted.add(c.code);
        inCards.add((code: c.code, count: delta[c.code]!));
      }
    }
    // 换入的卡也可能不在副卡组里（理论上不会，兜底避免漏显示）。
    for (final entry in delta.entries) {
      if (entry.value > 0 && emitted.add(entry.key)) {
        inCards.add((code: entry.key, count: entry.value));
      }
    }

    // 换出：出战区少掉的。按基准主卡组 → 额外卡组顺序输出。
    final outCards = <({int code, int count})>[];
    final outSeen = <int>{};
    for (final c in [...baseline.main, ...baseline.extra]) {
      if (!outSeen.contains(c.code) && (delta[c.code] ?? 0) < 0) {
        outSeen.add(c.code);
        outCards.add((code: c.code, count: -delta[c.code]!));
      }
    }
    for (final entry in delta.entries) {
      if (entry.value < 0 && outSeen.add(entry.key)) {
        outCards.add((code: entry.key, count: -entry.value));
      }
    }

    return (inCards: inCards, outCards: outCards);
  }

  /// 换备是否做过调整（换牌清单非空）。
  bool get hasSidingChanges {
    final list = sidingSwapList;
    return list.inCards.isNotEmpty || list.outCards.isNotEmpty;
  }

  /// 自己是否已提交换备。
  bool get isSidingSubmitted => sidingSubmitted;

  bool get sidingAccepted =>
      stage is RoomSideDecking && (stage as RoomSideDecking).submissionAccepted;

  /// 对手（另一侧决斗位）是否已就绪。
  ///
  /// 未广播换备状态的服务器上，false 表示尚未确认。
  bool get isOpponentReady {
    final mySlot = selfType.slot;
    if (mySlot < 0 || mySlot > 3) return false;
    final opponents = players.where(
      (p) => p.pos >= 0 && p.pos <= 3 && (p.pos % 2) != (mySlot % 2),
    );
    return opponents.isNotEmpty && opponents.every((p) => p.ready);
  }

  // ── match 比分（BO3）────────────────────────────────────────────────

  /// 已打完的局数（含平局）。
  int get matchGamesPlayed => myMatchWins + opponentMatchWins + matchDraws;

  /// 当前是第几局（1 起）。已打完 0 局时是第 1 局；换备必然发生在下一局之前。
  int get matchGameNumber => matchGamesPlayed + 1;

  /// 当前局号展示文本：`GAME 1 / 3`。
  ///
  /// 只在还没打完两胜时显示为 BO3；超过 3 局（异常累计，如断线重连后
  /// 计数错位）时上限跟着实际局数走，避免出现 `GAME 4 / 3`。
  String get matchGameLabel {
    final current = matchGameNumber;
    final bestOf = current > 3 ? current : 3;
    return 'GAME $current / $bestOf';
  }

  /// 本场是否已分出胜负（任一方拿到 2 胜）。
  ///
  /// 平局不计胜场，所以 BO3 理论上可能打超过 3 局；调用方不要用它推算
  /// 「还剩几局」，只用来判断要不要继续显示比分板。
  bool get isMatchOver => myMatchWins >= 2 || opponentMatchWins >= 2;

  /// 比分展示文本（`1 : 0`）。
  String get matchScoreLabel => '$myMatchWins : $opponentMatchWins';
}
