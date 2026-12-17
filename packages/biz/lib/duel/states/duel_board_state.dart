import 'package:duelink/duelink.dart';
import 'package:flutter/foundation.dart';

import 'field_card.dart';
import '../../util/field_zone_key.dart';
// 注：与 duel_field_state 存在双向 import——座位/队伍映射（teamOfSeat /
// seatsOfTeam）与提示卡码解析按拆分约定仍留在聚合文件，board 侧按需引用。
// Dart 允许 import 环，双方都只在方法体内引用。
import 'duel_field_helpers.dart';
import 'duel_effect_events.dart';

export 'duel_effect_events.dart';

/// 服务器下发的卡牌关系类型（MSG_CARD_TARGET / MSG_EQUIP）。
enum DuelCardLinkKind { cardTarget, equip }

/// 一条「来源卡 → 目标卡」的持久关系；两端都是场地槽位 key。
@immutable
class DuelCardLink {
  const DuelCardLink({
    required this.kind,
    required this.sourceKey,
    required this.targetKey,
  });

  final DuelCardLinkKind kind;
  final String sourceKey;
  final String targetKey;

  @override
  bool operator ==(Object other) =>
      other is DuelCardLink &&
      other.kind == kind &&
      other.sourceKey == sourceKey &&
      other.targetKey == targetKey;

  @override
  int get hashCode => Object.hash(kind, sourceKey, targetKey);

  @override
  String toString() => 'DuelCardLink($kind $sourceKey -> $targetKey)';
}

enum DuelRelationEventType { becomeTarget, cardTarget, cancelTarget, equip }

/// 对象/装备关系消息产生的一次瞬时视觉事件；用于脉冲/闪光反馈。
@immutable
class DuelRelationEvent {
  const DuelRelationEvent({
    required this.id,
    required this.type,
    this.sourceKey,
    this.targetKeys = const [],
  });

  final int id;
  final DuelRelationEventType type;
  final String? sourceKey;
  final List<String> targetKeys;

  @override
  bool operator ==(Object other) =>
      other is DuelRelationEvent &&
      other.id == id &&
      other.type == type &&
      other.sourceKey == sourceKey &&
      listEquals(other.targetKeys, targetKeys);

  @override
  int get hashCode =>
      Object.hash(id, type, sourceKey, Object.hashAll(targetKeys));
}

/// 卡片移动事件（MSG_MOVE 的表现层信号）。
///
/// 与 SummonEffectEvent / DrawAnimationEvent 同构：applyMove 时生成，
/// id 单调递增（cardMoveTick），表现层按 id diff 驱动飞牌动画。
///
/// 隐私纪律：任何涉及对方手牌（from 或 to 是对方 HAND）的移动，
/// [code] 恒为 0（渲染卡背），与 isOpponentDeckToHand 的 0 占位一致。
class CardMoveEvent {
  const CardMoveEvent({
    required this.id,
    required this.code,
    required this.fromController,
    required this.fromLocation,
    required this.fromSequence,
    required this.toController,
    required this.toLocation,
    required this.toSequence,
  });

  /// 单调递增事件序号（与 state.cardMoveTick 同步）。
  final int id;

  /// 卡码；涉及对方手牌或不可知时为 0（表现层渲染卡背）。
  final int code;

  final int fromController;
  final int fromLocation;
  final int fromSequence;
  final int toController;
  final int toLocation;
  final int toSequence;
}

/// 场地事实状态：场上卡、各区域内容与计数、卡片移动事件。
///
/// 从 `DuelFieldState` 拆出。只保留「牌在哪、还剩几张小、牌怎么动」
/// 这类对局事实，不含 LP / 阶段 / 纯表现事件。
@immutable
class DuelBoardState {
  const DuelBoardState({
    this.fieldCards = const {},
    this.selfHand = const [],
    this.opponentHand = const [],
    this.selfGraveCodes = const [],
    this.opponentGraveCodes = const [],
    this.selfRemovedCodes = const [],
    this.opponentRemovedCodes = const [],
    this.selfExtraCodes = const [],
    this.opponentExtraCodes = const [],
    this.knownSelfExtraDeckCodes = const [],
    this.selfDeck = 0,
    this.selfExtra = 0,
    this.selfGrave = 0,
    this.selfRemoved = 0,
    this.oppDeck = 0,
    this.oppExtra = 0,
    this.oppGrave = 0,
    this.oppRemoved = 0,
    this.myController = 0,
    this.mySeat = -1,
    this.roomMode,
    this.cardMoveEvent,
    this.cardMoveTick = 0,
    this.summonEffectEvent,
    this.summonEffectTick = 0,
    this.drawAnimationEvent,
    this.drawAnimationTick = 0,
    this.swapTick = 0,
    this.graveDeckSwapTick = 0,
    this.graveDeckSwapPlayer = 0,
    this.aiNameTick = 0,
    this.aiName = '',
    this.sibylNameTick = 0,
    this.sibylSelfName = '',
    this.sibylOppName = '',
    this.battlePresentation,
    this.lastSummonKey,
    this.lastAttackFrom,
    this.lastAttackTo,
    this.attackEventId = 0,
    this.effectTargetKeys = const {},
    this.cardLinks = const {},
    this.relationEvent,
    this.relationTick = 0,
  });

  final Map<String, FieldCard> fieldCards;
  final List<int> selfHand;
  final List<int> opponentHand;
  final List<int> selfGraveCodes;
  final List<int> opponentGraveCodes;
  final List<int> selfRemovedCodes;
  final List<int> opponentRemovedCodes;
  final List<int> selfExtraCodes;
  final List<int> opponentExtraCodes;
  final List<int> knownSelfExtraDeckCodes;
  final int selfDeck;
  final int selfExtra;
  final int selfGrave;
  final int selfRemoved;
  final int oppDeck;
  final int oppExtra;
  final int oppGrave;
  final int oppRemoved;
  final int myController;
  final int mySeat;
  final RoomMode? roomMode;

  /// 最近一次卡片移动事件（MSG_MOVE，抽卡除外）与单调 tick。
  /// 表现层按 tick diff 播放飞牌动画。
  final CardMoveEvent? cardMoveEvent;
  final int cardMoveTick;

  /// 召唤 / 抽卡 / 战斗 / 洗切等场地表现事件。
  /// 这些事件由场地事实（card/position/zone）派生，统一由 board 持有。
  final SummonEffectEvent? summonEffectEvent;
  final int summonEffectTick;
  final DrawAnimationEvent? drawAnimationEvent;
  final int drawAnimationTick;
  final int swapTick;
  final int graveDeckSwapTick;
  final int graveDeckSwapPlayer;
  final int aiNameTick;
  final String aiName;
  final int sibylNameTick;
  final String sibylSelfName;
  final String sibylOppName;
  final BattlePresentation? battlePresentation;
  final String? lastSummonKey;
  final String? lastAttackFrom;
  final String? lastAttackTo;
  final int attackEventId;

  /// 被效果取为对象（MSG_BECOME_TARGET）的槽位 key 集合。
  final Set<String> effectTargetKeys;

  /// MSG_CARD_TARGET / MSG_EQUIP 建立的持久关系。
  final Set<DuelCardLink> cardLinks;

  /// 最近一次对象/装备关系消息及其单调 tick。
  final DuelRelationEvent? relationEvent;
  final int relationTick;

  // ──────────────────────────────────────────
  // 场地槽位/区域派生（只依赖 board 字段，因此归 board）
  // ──────────────────────────────────────────

  /// FZONE（融合怪兽区）归一到 SZONE + sequence 5：场地上的卡槽统一按
  /// 「魔法/陷阱区 seq=5」表示，前端不再区分融合区与后场。
  static int normalizeZone(int zone) {
    if ((zone & CARD_ZONE_FZONE) != 0) {
      return CARD_ZONE_SZONE;
    }
    return zone;
  }

  static int normalizeSequence(int zone, int sequence) {
    if ((zone & CARD_ZONE_FZONE) != 0) {
      return 5;
    }
    return sequence;
  }

  bool isOnFieldLocation(int location) {
    return (location & CARD_ZONE_ONFIELD) != 0 ||
        (location & CARD_ZONE_FZONE) != 0;
  }

  /// 场地卡的槽位 key：controller_zone_sequence（FZONE 已归一）。
  String fieldCardKey(int controller, int zone, int sequence) {
    return zoneKeyOf(
      controller,
      normalizeZone(zone),
      normalizeSequence(zone, sequence),
    );
  }

  /// 读取可被浏览的公共区域卡片代码列表。
  List<int> getZoneCodes(String zoneKey) {
    switch (zoneKey) {
      case 'self_grave':
        return selfGraveCodes;
      case 'opp_grave':
        return opponentGraveCodes;
      case 'self_removed':
        return selfRemovedCodes;
      case 'opp_removed':
        return opponentRemovedCodes;
      case 'self_extra':
        return selfExtraCodes;
      case 'opp_extra':
        return opponentExtraCodes;
      default:
        return const [];
    }
  }

  /// 返回公共区域最上面一张可展示卡的卡密，未知/空区域返回 0。
  int topZoneCode(String zoneKey) {
    final codes = getZoneCodes(zoneKey);
    for (var sequence = codes.length - 1; sequence >= 0; sequence--) {
      final code = codes[sequence];
      if (code > 0) return code;
    }
    return 0;
  }

  /// 指定控制者在 GRAVE/REMOVED/EXTRA 区域的卡密列表，非这些区域返回 null。
  List<int>? zoneCodeListFor(int controller, int location) {
    final isSelf = controller == myController;
    if (location & CARD_ZONE_EXTRA != 0) {
      return isSelf ? selfExtraCodes : opponentExtraCodes;
    }
    if (location & CARD_ZONE_GRAVE != 0) {
      return isSelf ? selfGraveCodes : opponentGraveCodes;
    }
    if (location & CARD_ZONE_REMOVED != 0) {
      return isSelf ? selfRemovedCodes : opponentRemovedCodes;
    }
    return null;
  }

  // ──────────────────────────────────────────
  // 座位 ↔ 引擎玩家映射（players 由调用方传入：那是 hud 的字段）
  // ──────────────────────────────────────────

  /// 是否 tag（双打）模式。
  ///
  /// 优先取房间选项 [roomMode]；房间信息尚未同步（null）时退回
  /// 「存在 4 个决斗座位」启发式：1v1 只有座位 0/1，tag 为 0..3。
  /// 该启发式只在房间信息缺失时兜底，正常流程 roomMode 会在进房后即同步。
  ///
  /// [players] 是 hud 字段：拆分后由调用方（编排层/聚合视图）传入，
  /// 避免 board 反向依赖 hud 的 provider。
  bool isTagMode(List<PlayerInfo> players) {
    final mode = roomMode;
    if (mode != null) return mode == RoomMode.tag;
    return players.where((p) => p.pos >= 0 && p.pos <= 3).length >= 4;
  }

  /// 引擎玩家编号 → 展示侧队伍/座位号，以「我方引擎编号 [myController]
  /// ↔ 我方座位 [mySeat]」为锚点。
  ///
  /// 服务端在猜拳后会按胜者的先/后攻选择交换 players[]（single_duel.cpp
  /// TPResult：(tp && type==1) || (!tp && type==0) 时 swap），交换后
  /// 引擎编号 ≠ 房间座位号——四种猜拳结果里有两种会触发。旧的
  /// 「座位号 == 引擎编号」假设此时会把玩家名与 LP/场面错位，
  /// 观感即"我方生命值和对方生命值对调"。锚点事实（我坐在 [mySeat]、
  /// 我的引擎编号是 [myController]）恒真，对方侧由此推出。
  /// [mySeat] 未知（观战位/尚未同步）时退回旧假设（引擎编号 == 座位号）。
  int teamOfEnginePlayer(int player, List<PlayerInfo> players) {
    if (mySeat < 0 || mySeat > 3) return player;
    if (!isTagMode(players)) {
      // 1v1 座位只会是 0/1；异常值退回旧假设兜底。
      if (mySeat > 1) return player;
      return player == myController ? mySeat : 1 - mySeat;
    }
    final myTeam = teamOfSeat(mySeat);
    return player == myController ? myTeam : 1 - myTeam;
  }

  /// 把引擎玩家编号解析为展示用玩家名。
  ///
  /// 先经 [teamOfEnginePlayer] 做「引擎编号 → 座位/队伍」锚点映射
  /// （抵御服务端 TPResult 交换 players[] 造成的编号≠座位），
  /// 再按座位列表解析名字。
  /// tag 模式：引擎只有两个「玩家」（两支队伍），无法与 4 个座位
  /// 一一对应，尝试用回合数推导当前行动的队友：ocgcore 中回合 1..4
  /// 依次对应座位轮转，handleStart 把 turnCount 置 1 且每条
  /// MSG_NEW_TURN（含第 1 回合）自增一次，故第 T 回合时
  /// turnCount == T+1，当前座位 = (turnCount - 2) % 4。
  String playerNameOf(
    int player,
    List<PlayerInfo> players, {
    required int turnCount,
  }) {
    final team = teamOfEnginePlayer(player, players);
    final seats = seatsOfTeam(team, players);
    if (seats.isEmpty) return '玩家$player';
    if (seats.length == 1) return seats.first.name;
    // 推导当前行动座位；turnCount 尚未走过首个 MSG_NEW_TURN 时无法推导。
    if (turnCount >= 2) {
      final expectedSeat = (turnCount - 2) % 4;
      if (teamOfSeat(expectedSeat) == team) {
        for (final seat in seats) {
          if (seat.pos == expectedSeat) return seat.name;
        }
      }
    }
    // 局限：对局中重连/中途观战/跳回合等使 turnCount 与实际座位轮转脱节时，
    // 无法确定当前行动的队友，退回队伍首个座位。
    return seats.first.name;
  }

  // ──────────────────────────────────────────
  // 判等
  // ──────────────────────────────────────────

  /// 字段级判等：List/Map 按实例判等。
  ///
  /// 本状态一律经 copyWith 生成新快照、未改动的集合复用同一实例，
  /// 因此实例判等等价于「内容未变」：内容真变了必然换新实例，不会漏通知。
  /// 这既让四个子状态可整体比较（切片订阅不因等值新快照重建），
  /// 也避免了深比较在热路径上的开销。
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelBoardState &&
        other.fieldCards == fieldCards &&
        other.selfHand == selfHand &&
        other.opponentHand == opponentHand &&
        other.selfGraveCodes == selfGraveCodes &&
        other.opponentGraveCodes == opponentGraveCodes &&
        other.selfRemovedCodes == selfRemovedCodes &&
        other.opponentRemovedCodes == opponentRemovedCodes &&
        other.selfExtraCodes == selfExtraCodes &&
        other.opponentExtraCodes == opponentExtraCodes &&
        other.knownSelfExtraDeckCodes == knownSelfExtraDeckCodes &&
        other.selfDeck == selfDeck &&
        other.selfExtra == selfExtra &&
        other.selfGrave == selfGrave &&
        other.selfRemoved == selfRemoved &&
        other.oppDeck == oppDeck &&
        other.oppExtra == oppExtra &&
        other.oppGrave == oppGrave &&
        other.oppRemoved == oppRemoved &&
        other.myController == myController &&
        other.mySeat == mySeat &&
        other.roomMode == roomMode &&
        other.cardMoveEvent == cardMoveEvent &&
        other.cardMoveTick == cardMoveTick &&
        other.summonEffectEvent == summonEffectEvent &&
        other.summonEffectTick == summonEffectTick &&
        other.drawAnimationEvent == drawAnimationEvent &&
        other.drawAnimationTick == drawAnimationTick &&
        other.swapTick == swapTick &&
        other.graveDeckSwapTick == graveDeckSwapTick &&
        other.graveDeckSwapPlayer == graveDeckSwapPlayer &&
        other.aiNameTick == aiNameTick &&
        other.aiName == aiName &&
        other.sibylNameTick == sibylNameTick &&
        other.sibylSelfName == sibylSelfName &&
        other.sibylOppName == sibylOppName &&
        other.battlePresentation == battlePresentation &&
        other.lastSummonKey == lastSummonKey &&
        other.lastAttackFrom == lastAttackFrom &&
        other.lastAttackTo == lastAttackTo &&
        other.attackEventId == attackEventId &&
        setEquals(other.effectTargetKeys, effectTargetKeys) &&
        setEquals(other.cardLinks, cardLinks) &&
        other.relationEvent == relationEvent &&
        other.relationTick == relationTick &&
        true;
  }

  @override
  int get hashCode => Object.hashAll([
    fieldCards,
    selfHand,
    opponentHand,
    selfGraveCodes,
    opponentGraveCodes,
    selfRemovedCodes,
    opponentRemovedCodes,
    selfExtraCodes,
    opponentExtraCodes,
    knownSelfExtraDeckCodes,
    selfDeck,
    selfExtra,
    selfGrave,
    selfRemoved,
    oppDeck,
    oppExtra,
    oppGrave,
    oppRemoved,
    myController,
    mySeat,
    roomMode,
    cardMoveEvent,
    cardMoveTick,
    summonEffectEvent,
    summonEffectTick,
    drawAnimationEvent,
    drawAnimationTick,
    swapTick,
    graveDeckSwapTick,
    graveDeckSwapPlayer,
    aiNameTick,
    aiName,
    sibylNameTick,
    sibylSelfName,
    sibylOppName,
    battlePresentation,
    lastSummonKey,
    lastAttackFrom,
    lastAttackTo,
    attackEventId,
    effectTargetKeys,
    cardLinks,
    relationEvent,
    relationTick,
  ]);
}

/// `copyWith` 的「未传参」哨兵：区分「没传」与「显式传 null」。
const Object _undefined = Object();

extension DuelBoardStateCopy on DuelBoardState {
  DuelBoardState copyWith({
    Map<String, FieldCard>? fieldCards,
    List<int>? selfHand,
    List<int>? opponentHand,
    List<int>? selfGraveCodes,
    List<int>? opponentGraveCodes,
    List<int>? selfRemovedCodes,
    List<int>? opponentRemovedCodes,
    List<int>? selfExtraCodes,
    List<int>? opponentExtraCodes,
    List<int>? knownSelfExtraDeckCodes,
    int? selfDeck,
    int? selfExtra,
    int? selfGrave,
    int? selfRemoved,
    int? oppDeck,
    int? oppExtra,
    int? oppGrave,
    int? oppRemoved,
    int? myController,
    int? mySeat,
    Object? roomMode = _undefined,
    Object? cardMoveEvent = _undefined,
    int? cardMoveTick,
    Object? summonEffectEvent = _undefined,
    int? summonEffectTick,
    Object? drawAnimationEvent = _undefined,
    int? drawAnimationTick,
    int? swapTick,
    int? graveDeckSwapTick,
    int? graveDeckSwapPlayer,
    int? aiNameTick,
    String? aiName,
    int? sibylNameTick,
    String? sibylSelfName,
    String? sibylOppName,
    Object? battlePresentation = _undefined,
    Object? lastSummonKey = _undefined,
    Object? lastAttackFrom = _undefined,
    Object? lastAttackTo = _undefined,
    int? attackEventId,
    Set<String>? effectTargetKeys,
    Set<DuelCardLink>? cardLinks,
    Object? relationEvent = _undefined,
    int? relationTick,
  }) => DuelBoardState(
    fieldCards: fieldCards ?? this.fieldCards,
    selfHand: selfHand ?? this.selfHand,
    opponentHand: opponentHand ?? this.opponentHand,
    selfGraveCodes: selfGraveCodes ?? this.selfGraveCodes,
    opponentGraveCodes: opponentGraveCodes ?? this.opponentGraveCodes,
    selfRemovedCodes: selfRemovedCodes ?? this.selfRemovedCodes,
    opponentRemovedCodes: opponentRemovedCodes ?? this.opponentRemovedCodes,
    selfExtraCodes: selfExtraCodes ?? this.selfExtraCodes,
    opponentExtraCodes: opponentExtraCodes ?? this.opponentExtraCodes,
    knownSelfExtraDeckCodes:
        knownSelfExtraDeckCodes ?? this.knownSelfExtraDeckCodes,
    selfDeck: selfDeck ?? this.selfDeck,
    selfExtra: selfExtra ?? this.selfExtra,
    selfGrave: selfGrave ?? this.selfGrave,
    selfRemoved: selfRemoved ?? this.selfRemoved,
    oppDeck: oppDeck ?? this.oppDeck,
    oppExtra: oppExtra ?? this.oppExtra,
    oppGrave: oppGrave ?? this.oppGrave,
    oppRemoved: oppRemoved ?? this.oppRemoved,
    myController: myController ?? this.myController,
    mySeat: mySeat ?? this.mySeat,
    roomMode: identical(roomMode, _undefined)
        ? this.roomMode
        : roomMode as RoomMode?,
    cardMoveEvent: identical(cardMoveEvent, _undefined)
        ? this.cardMoveEvent
        : cardMoveEvent as CardMoveEvent?,
    cardMoveTick: cardMoveTick ?? this.cardMoveTick,
    summonEffectEvent: identical(summonEffectEvent, _undefined)
        ? this.summonEffectEvent
        : summonEffectEvent as SummonEffectEvent?,
    summonEffectTick: summonEffectTick ?? this.summonEffectTick,
    drawAnimationEvent: identical(drawAnimationEvent, _undefined)
        ? this.drawAnimationEvent
        : drawAnimationEvent as DrawAnimationEvent?,
    drawAnimationTick: drawAnimationTick ?? this.drawAnimationTick,
    swapTick: swapTick ?? this.swapTick,
    graveDeckSwapTick: graveDeckSwapTick ?? this.graveDeckSwapTick,
    graveDeckSwapPlayer: graveDeckSwapPlayer ?? this.graveDeckSwapPlayer,
    aiNameTick: aiNameTick ?? this.aiNameTick,
    aiName: aiName ?? this.aiName,
    sibylNameTick: sibylNameTick ?? this.sibylNameTick,
    sibylSelfName: sibylSelfName ?? this.sibylSelfName,
    sibylOppName: sibylOppName ?? this.sibylOppName,
    battlePresentation: identical(battlePresentation, _undefined)
        ? this.battlePresentation
        : battlePresentation as BattlePresentation?,
    lastSummonKey: identical(lastSummonKey, _undefined)
        ? this.lastSummonKey
        : lastSummonKey as String?,
    lastAttackFrom: identical(lastAttackFrom, _undefined)
        ? this.lastAttackFrom
        : lastAttackFrom as String?,
    lastAttackTo: identical(lastAttackTo, _undefined)
        ? this.lastAttackTo
        : lastAttackTo as String?,
    attackEventId: attackEventId ?? this.attackEventId,
    effectTargetKeys: effectTargetKeys ?? this.effectTargetKeys,
    cardLinks: cardLinks ?? this.cardLinks,
    relationEvent: identical(relationEvent, _undefined)
        ? this.relationEvent
        : relationEvent as DuelRelationEvent?,
    relationTick: relationTick ?? this.relationTick,
  );
}
