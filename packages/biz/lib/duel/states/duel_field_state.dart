import 'package:duelink/duelink.dart';
import 'package:flutter/foundation.dart';

import 'duel_effect_state.dart';
import 'duel_board_state.dart';
import 'duel_chain_state.dart';
import 'field_card.dart';
import 'duel_hud_state.dart';
import 'duel_log_state.dart';

// ──────────────────────────────────────────
// 顶层纯函数（战场口径的公共定义）
// ──────────────────────────────────────────

/// MSG_SELECT_OPTION / MSG_HINT 的 description 值里可能携带卡密
/// （直接是卡密，或高 4 位标记 + 卡密），无法解析时返回 null。
int? cardCodeFromDescriptionValue(int value) {
  if (value <= 0) return null;
  if (value >= 1000000 && value <= 99999999) return value;
  final code = value >> 4;
  if (code < 1000000 || code > 99999999) return null;
  return code;
}

// ──────────────────────────────────────────
// Tag（双打）模式的座位 ↔ 引擎玩家映射
// ──────────────────────────────────────────

/// Tag 模式下座位所属队伍（ocgcore 约定：座位 0,2 = 队伍 0；座位 1,3 = 队伍 1）。
///
/// Tag 对局里引擎只有两个「玩家」（即两支队伍），服务器消息里的 player
/// 字段是队伍编号 0/1，与 4 个决斗座位号不一一对应，展示前需经此映射。
/// 1v1 下座位号只有 0/1，$pos % 2 == pos$，映射天然退化为恒等。
int teamOfSeat(int pos) => pos % 2;

/// [team] 队伍在 [players] 中的全部决斗座位（按座位号升序）。
///
/// 只统计决斗座位（pos 0..3）：观战位（pos==7）不参与队伍映射。
List<PlayerInfo> seatsOfTeam(int team, List<PlayerInfo> players) {
  final seats = players
      .where((p) => p.pos >= 0 && p.pos <= 3 && teamOfSeat(p.pos) == team)
      .toList(growable: false);
  seats.sort((a, b) => a.pos.compareTo(b.pos));
  return seats;
}

/// 一侧玩家名展示：tag 模式把同队队友名字用 " / " 连接（如 "A / B"），
/// 1v1 每队恰有一个座位，输出与旧的 $pos$ 精确匹配逻辑一致。
/// 该侧没有任何座位时返回 [fallback]。
String teamDisplayName(
  int team,
  List<PlayerInfo> players, {
  required String fallback,
}) {
  final names = seatsOfTeam(team, players).map((p) => p.name);
  if (names.isEmpty) return fallback;
  return names.join(' / ');
}

// ──────────────────────────────────────────
// 聚合状态（只读视图）
// ──────────────────────────────────────────

/// 战场聚合快照：board / hud / effect / chain 四个子状态 + 平铺只读 getter。
///
/// 拆分后不再有单体 notifier 持有它：写入按字段归属拆到四个子 notifier，
/// 跨 provider 的复合消息由 `DuelFieldOrchestrator` 编排；本类只用于
/// 「一起读」的场景（派生 provider / 页面 / 单元测试），
/// 平铺 getter 让旧调用点（$state.selfLp$ 等）无需改口径。
@immutable
class DuelFieldState {
  const DuelFieldState({
    this.board = const DuelBoardState(),
    this.hud = const DuelHudState(),
    this.effect = const DuelEffectState(),
    this.chain = const DuelChainState(),
    this.log = const DuelLogState(),
  });

  final DuelBoardState board;
  final DuelHudState hud;
  final DuelEffectState effect;
  final DuelChainState chain;
  final DuelLogState log;

  // ── board ──
  Map<String, FieldCard> get fieldCards => board.fieldCards;
  List<int> get selfHand => board.selfHand;
  List<int> get opponentHand => board.opponentHand;
  List<int> get selfGraveCodes => board.selfGraveCodes;
  List<int> get opponentGraveCodes => board.opponentGraveCodes;
  List<int> get selfRemovedCodes => board.selfRemovedCodes;
  List<int> get opponentRemovedCodes => board.opponentRemovedCodes;
  List<int> get selfExtraCodes => board.selfExtraCodes;
  List<int> get opponentExtraCodes => board.opponentExtraCodes;
  List<int> get knownSelfExtraDeckCodes => board.knownSelfExtraDeckCodes;
  int get selfDeck => board.selfDeck;
  int get selfExtra => board.selfExtra;
  int get selfGrave => board.selfGrave;
  int get selfRemoved => board.selfRemoved;
  int get oppDeck => board.oppDeck;
  int get oppExtra => board.oppExtra;
  DeckTopInfo? get selfDeckTop => board.selfDeckTop;
  DeckTopInfo? get oppDeckTop => board.oppDeckTop;
  int get oppGrave => board.oppGrave;
  int get oppRemoved => board.oppRemoved;
  int get myController => board.myController;
  int get mySeat => board.mySeat;
  RoomMode? get roomMode => board.roomMode;
  CardMoveEvent? get cardMoveEvent => board.cardMoveEvent;
  int get cardMoveTick => board.cardMoveTick;
  List<String> get duelLogs => log.logs;

  // ── hud ──
  int get selfLp => hud.selfLp;
  int get opponentLp => hud.opponentLp;
  int get startLp => hud.startLp;
  int get currentPlayer => hud.currentPlayer;
  bool get waitingForOpponent => hud.waitingForOpponent;
  DuelPhase get phase => hud.phase;
  int get turnCount => hud.turnCount;
  int get selfTimeLeft => hud.selfTimeLeft;
  int get opponentTimeLeft => hud.opponentTimeLeft;
  int get selfLpDelta => hud.selfLpDelta;
  int get opponentLpDelta => hud.opponentLpDelta;
  int get selfLpEventId => hud.selfLpEventId;
  int get opponentLpEventId => hud.opponentLpEventId;
  LpChangeEvent? get lpChangeEvent => hud.lpChangeEvent;
  int get lpChangeTick => hud.lpChangeTick;
  List<PlayerInfo> get players => hud.players;
  Map<String, Object?>? get duelResult => hud.duelResult;

  // ── effect ──
  SummonEffectEvent? get summonEffectEvent => effect.summonEffectEvent;
  int get summonEffectTick => effect.summonEffectTick;
  DrawAnimationEvent? get drawAnimationEvent => effect.drawAnimationEvent;
  int get drawAnimationTick => effect.drawAnimationTick;
  int get deckShuffleTick => effect.deckShuffleTick;
  int get deckShufflePlayer => effect.deckShufflePlayer;
  int get extraShuffleTick => effect.extraShuffleTick;
  int get extraShufflePlayer => effect.extraShufflePlayer;
  int get selfDeckShuffleTick => effect.selfDeckShuffleTick;
  int get oppDeckShuffleTick => effect.oppDeckShuffleTick;
  int get selfExtraShuffleTick => effect.selfExtraShuffleTick;
  int get oppExtraShuffleTick => effect.oppExtraShuffleTick;
  int get handShuffleTick => effect.handShuffleTick;
  int get handShufflePlayer => effect.handShufflePlayer;
  BattlePresentation? get battlePresentation => effect.battlePresentation;
  bool get inDamageStep => effect.inDamageStep;
  String? get lastSummonKey => effect.lastSummonKey;
  String? get lastAttackFrom => effect.lastAttackFrom;
  String? get lastAttackTo => effect.lastAttackTo;
  int get attackEventId => effect.attackEventId;

  // ── chain ──
  List<ChainLink> get chains => chain.chains;
  bool get chainSealed => chain.chainSealed;

  // ──────────────────────────────────────────
  // 过渡期转调（口径单一实现留在对应子状态）
  // ──────────────────────────────────────────

  /// 读取可被浏览的公共区域卡片代码列表。
  List<int> getZoneCodes(String zoneKey) => board.getZoneCodes(zoneKey);

  /// 返回公共区域最上面一张可展示卡的卡密，未知/空区域返回 0。
  int topZoneCode(String zoneKey) => board.topZoneCode(zoneKey);

  /// 指定控制者在 GRAVE/REMOVED/EXTRA 区域的卡密列表，非这些区域返回 null。
  List<int>? zoneCodeListFor(int controller, int location) =>
      board.zoneCodeListFor(controller, location);

  bool isOnFieldLocation(int location) => board.isOnFieldLocation(location);

  String fieldCardKey(int controller, int zone, int sequence) =>
      board.fieldCardKey(controller, zone, sequence);

  /// 是否 tag（双打）模式：座位列表来自 hud，这里补齐参数转调 board。
  bool get isTagMode => board.isTagMode(hud.players);

  /// 引擎玩家编号 → 展示侧队伍/座位号（见 DuelBoardState.teamOfEnginePlayer）。
  int teamOfEnginePlayer(int player) =>
      board.teamOfEnginePlayer(player, hud.players);

  /// 引擎玩家编号 → 展示用玩家名（见 DuelBoardState.playerNameOf）。
  String playerNameOf(int player) =>
      board.playerNameOf(player, hud.players, turnCount: hud.turnCount);

  /// 四子状态整体判等：任一子状态变化都算变化。
  ///
  /// 子状态自身按字段/实例判等（见各子状态的 ==），因此「等值新快照」
  /// 不会让聚合视图误报变化（视图 provider / 切片订阅都不会重建）。
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelFieldState &&
        other.board == board &&
        other.hud == hud &&
        other.effect == effect &&
        other.chain == chain;
  }

  @override
  int get hashCode => Object.hash(board, hud, effect, chain, log);

  @override
  String toString() =>
      'DuelFieldState(board: $board, hud: $hud, effect: $effect, chain: $chain)';
}

// ──────────────────────────────────────────
// 页面细粒度订阅切片
// ──────────────────────────────────────────
//
// 切片为 record：Dart record 自带结构判等，Riverpod Provider/select
// 仅在切片内容变化时通知下游，替代整页 watch 全部子状态的重建。
// List 字段按实例判等——子状态为不可变 copyWith 纪律，内容未变时复用
// 实例，恰好等价"内容未变不重建"。

/// 场地事实切片（board 子状态）。
typedef DuelBoardSlice = ({
  int myController,
  List<int> selfHand,
  List<int> opponentHand,
  int selfDeck,
  int oppDeck,
  int selfExtra,
  int oppExtra,
  int selfGrave,
  int oppGrave,
  int selfRemoved,
  int oppRemoved,
});

DuelBoardSlice selectBoardSlice(DuelBoardState s) => (
  myController: s.myController,
  selfHand: s.selfHand,
  opponentHand: s.opponentHand,
  selfDeck: s.selfDeck,
  oppDeck: s.oppDeck,
  selfExtra: s.selfExtra,
  oppExtra: s.oppExtra,
  selfGrave: s.selfGrave,
  oppGrave: s.oppGrave,
  selfRemoved: s.selfRemoved,
  oppRemoved: s.oppRemoved,
);

/// 顶部 HUD 切片（hud 子状态）。
typedef DuelHudSlice = ({
  int currentPlayer,
  int selfLp,
  int opponentLp,
  int selfLpDelta,
  int opponentLpDelta,
  int selfLpEventId,
  int opponentLpEventId,
  int turnCount,
  int selfTimeLeft,
  int opponentTimeLeft,
});

DuelHudSlice selectHudSlice(DuelHudState s) => (
  currentPlayer: s.currentPlayer,
  selfLp: s.selfLp,
  opponentLp: s.opponentLp,
  selfLpDelta: s.selfLpDelta,
  opponentLpDelta: s.opponentLpDelta,
  selfLpEventId: s.selfLpEventId,
  opponentLpEventId: s.opponentLpEventId,
  turnCount: s.turnCount,
  selfTimeLeft: s.selfTimeLeft,
  opponentTimeLeft: s.opponentTimeLeft,
);
