import 'package:flutter/foundation.dart';
import 'dart:collection';
import 'package:resource_data/card_info.dart' as pkg;

/// 召唤特效事件（通用层：几何召唤阵 + 粒子 + 卡图显现）。
///
/// 在 *_SUMMONED / MSG_SET 到达时由 duel_field_state 发出，
/// 经状态快照（tick 自增信号）推到表现层播放，语义同
/// deckShuffleTick / DrawAnimationEvent 的 tick 范式。

/// 召唤特效类型（决定配色与是否升卡图）。
///
/// normal/special/flip 由完成消息（'召唤'/'特殊召唤'/'反转召唤'）区分；
/// ritual/fusion/synchro/xyz/link 在 special 基础上按卡数据类型推断
/// （协议上都走 MSG_SP_SUMMONED）；set 为盖放（含怪兽与魔陷，
/// 背面放置不升卡图）。
enum SummonEffectType {
  normal,
  special,
  flip,
  set,
  ritual,
  fusion,
  synchro,
  xyz,
  link,
}

class SummonEffectEvent {
  /// 事件 id（= 发出时的 tick 值，单调递增）。
  final int id;

  /// 卡号（0 = 未知，如对手盖放）；卡图经 CardImageLoader 按 code 取。
  final int code;

  /// 目标卡槽标识（`controller_zone_sequence`，见 zoneKeyOf），定位世界坐标。
  final String zoneKey;

  final SummonEffectType type;

  const SummonEffectEvent({
    required this.id,
    required this.code,
    required this.zoneKey,
    required this.type,
  });
}

/// 依据完成消息与卡数据推断特效类型（纯函数，便于测试）。
///
/// [actionLabel] 为完成消息标签（'召唤'/'特殊召唤'/'反转召唤'）；
/// [info] 为卡数据（未加载完成时为 null，退回 special 配色）。
/// extra 差异化：仪式/融合/同调/超量/链接在协议上都是特殊召唤，
/// 按卡数据类型细分（灵摆融合等多类别卡取第一个命中项，
/// 优先级 link > xyz > synchro > fusion > ritual）。
SummonEffectType resolveSummonEffectType(
  String actionLabel,
  pkg.CardInfo? info,
) {
  var type = switch (actionLabel) {
    '召唤' => SummonEffectType.normal,
    '反转召唤' => SummonEffectType.flip,
    _ => SummonEffectType.special,
  };
  if (type == SummonEffectType.special && info != null) {
    if (info.isLink) {
      type = SummonEffectType.link;
    } else if (info.isXyz) {
      type = SummonEffectType.xyz;
    } else if (info.isSynchro) {
      type = SummonEffectType.synchro;
    } else if (info.isFusion) {
      type = SummonEffectType.fusion;
    } else if (info.isRitual) {
      type = SummonEffectType.ritual;
    }
  }
  return type;
}

/// 一次抽卡动画事件（MSG_DRAW 到达时由 duel_field_state 发出，
/// 经状态快照推到页面，由 [DrawAnimationQueue] 排队播放）。
class DrawAnimationEvent {
  final int id;
  final int player;
  final List<int> codes;
  final int turnCount;
  final bool revealCard;

  const DrawAnimationEvent({
    required this.id,
    required this.player,
    required this.codes,
    required this.turnCount,
    this.revealCard = false,
  });

  DrawAnimationEvent copyWith({
    int? id,
    int? player,
    List<int>? codes,
    int? turnCount,
    bool? revealCard,
  }) {
    return DrawAnimationEvent(
      id: id ?? this.id,
      player: player ?? this.player,
      codes: codes ?? this.codes,
      turnCount: turnCount ?? this.turnCount,
      revealCard: revealCard ?? this.revealCard,
    );
  }
}

/// [DrawAnimationQueue.submit] 的处理结果。
enum DrawQueueSubmitResult {
  /// 此前无播放中的动画：事件成为 active 并应立即开始播放。
  started,

  /// 与播放中事件同 id：就地替换 active（如 MSG_CONFIRM_CARDS 后的
  /// reveal 更新），不得重启动画。
  patchedActive,

  /// 与排队中事件同 id：就地替换该排队条目，顺序不变。
  patchedQueued,

  /// 新事件：追加到队尾，等待当前动画完成后按 FIFO 播放。
  enqueued,
}

/// 抽卡动画的页面级 FIFO 队列（纯逻辑，不含任何 widget/controller 依赖）。
///
/// 语义：
/// - 空闲时 submit 的事件立即成为 active（返回 [DrawQueueSubmitResult.started]）；
/// - 播放中到达的事件入队，不再像旧单槽实现那样打断当前动画
///   （连续抽卡——例如「天使的施舍」——会依次完整播放）；
/// - 同 id 更新不入队：命中 active 就地替换（动画不重启），
///   命中排队条目就地替换该条目；
/// - [drain] 在当前动画播完时调用：清掉 active 并取出队首成为新 active。
class DrawAnimationQueue {
  DrawAnimationEvent? _active;
  final Queue<DrawAnimationEvent> _pending = Queue<DrawAnimationEvent>();

  /// 正在播放的事件；无播放中动画时为 null。
  DrawAnimationEvent? get active => _active;

  /// 是否有正在播放的动画。
  bool get isPlaying => _active != null;

  /// 排队等待播放的事件（FIFO 顺序，只读快照，供测试/调试）。
  List<DrawAnimationEvent> get pending => List.unmodifiable(_pending);

  /// 提交一个事件。返回值表明页面应作出的反应，见 [DrawQueueSubmitResult]。
  DrawQueueSubmitResult submit(DrawAnimationEvent event) {
    final current = _active;
    if (current == null) {
      _active = event;
      return DrawQueueSubmitResult.started;
    }
    if (current.id == event.id) {
      // 同 id 更新命中 active：只换数据，不重启动画。
      _active = event;
      return DrawQueueSubmitResult.patchedActive;
    }
    // 同 id 更新命中排队条目：原地替换，保持队列顺序。
    // （Queue 无 indexWhere，借道 List 查找后再整体回填。）
    final asList = _pending.toList(growable: false);
    final queuedIndex = asList.indexWhere((e) => e.id == event.id);
    if (queuedIndex >= 0) {
      asList[queuedIndex] = event;
      _pending
        ..clear()
        ..addAll(asList);
      return DrawQueueSubmitResult.patchedQueued;
    }
    _pending.add(event);
    return DrawQueueSubmitResult.enqueued;
  }

  /// 当前动画播放完成：清掉 active，弹出队首成为新 active 并返回；
  /// 队列为空时返回 null（页面应移除动画层）。
  DrawAnimationEvent? drain() {
    _active = null;
    if (_pending.isEmpty) return null;
    _active = _pending.removeFirst();
    return _active;
  }

  /// 清空全部状态：页面 dispose / 新对局（MSG_START）重置时调用。
  void clear() {
    _active = null;
    _pending.clear();
  }

  /// active 或队列非空。
  bool get isNotEmpty => _active != null || _pending.isNotEmpty;
}

const _battlePresentationKeep = Object();

/// 攻击宣言/战斗数值呈现（波束 + 信息牌）：
/// 攻击方与防守方（直接攻击时为空）的卡槽与攻防面板数据。
class BattlePresentation {
  final String attackerZoneKey;
  final String? defenderZoneKey;
  final String attackerName;
  final String? defenderName;
  final int? attackerAttack;
  final int? attackerDefense;
  final int? attackerPosition;
  final int? defenderAttack;
  final int? defenderDefense;
  final int? defenderPosition;

  const BattlePresentation({
    required this.attackerZoneKey,
    required this.defenderZoneKey,
    required this.attackerName,
    required this.defenderName,
    this.attackerAttack,
    this.attackerDefense,
    this.attackerPosition,
    this.defenderAttack,
    this.defenderDefense,
    this.defenderPosition,
  });

  bool get isDirectAttack => defenderZoneKey == null;

  BattlePresentation copyWith({
    String? attackerZoneKey,
    Object? defenderZoneKey = _battlePresentationKeep,
    String? attackerName,
    Object? defenderName = _battlePresentationKeep,
    Object? attackerAttack = _battlePresentationKeep,
    Object? attackerDefense = _battlePresentationKeep,
    Object? attackerPosition = _battlePresentationKeep,
    Object? defenderAttack = _battlePresentationKeep,
    Object? defenderDefense = _battlePresentationKeep,
    Object? defenderPosition = _battlePresentationKeep,
  }) {
    return BattlePresentation(
      attackerZoneKey: attackerZoneKey ?? this.attackerZoneKey,
      defenderZoneKey: identical(defenderZoneKey, _battlePresentationKeep)
          ? this.defenderZoneKey
          : defenderZoneKey as String?,
      attackerName: attackerName ?? this.attackerName,
      defenderName: identical(defenderName, _battlePresentationKeep)
          ? this.defenderName
          : defenderName as String?,
      attackerAttack: identical(attackerAttack, _battlePresentationKeep)
          ? this.attackerAttack
          : attackerAttack as int?,
      attackerDefense: identical(attackerDefense, _battlePresentationKeep)
          ? this.attackerDefense
          : attackerDefense as int?,
      attackerPosition: identical(attackerPosition, _battlePresentationKeep)
          ? this.attackerPosition
          : attackerPosition as int?,
      defenderAttack: identical(defenderAttack, _battlePresentationKeep)
          ? this.defenderAttack
          : defenderAttack as int?,
      defenderDefense: identical(defenderDefense, _battlePresentationKeep)
          ? this.defenderDefense
          : defenderDefense as int?,
      defenderPosition: identical(defenderPosition, _battlePresentationKeep)
          ? this.defenderPosition
          : defenderPosition as int?,
    );
  }

  /// 值判等：biz 状态 copyWith 每次产出新实例，Flame 快照短路
  /// （FlameFieldSnapshot.==）依赖内容判等区分"战斗呈现是否真的变了"，
  /// 避免同内容新实例击穿短路导致全量槽位重建。
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BattlePresentation &&
        other.attackerZoneKey == attackerZoneKey &&
        other.defenderZoneKey == defenderZoneKey &&
        other.attackerName == attackerName &&
        other.defenderName == defenderName &&
        other.attackerAttack == attackerAttack &&
        other.attackerDefense == attackerDefense &&
        other.attackerPosition == attackerPosition &&
        other.defenderAttack == defenderAttack &&
        other.defenderDefense == defenderDefense &&
        other.defenderPosition == defenderPosition;
  }

  @override
  int get hashCode => Object.hash(
    attackerZoneKey,
    defenderZoneKey,
    attackerName,
    defenderName,
    attackerAttack,
    attackerDefense,
    attackerPosition,
    defenderAttack,
    defenderDefense,
    defenderPosition,
  );
}

/// 纯表现事件：召唤特效、抽卡动画、洗切信号、战斗演出。
///
/// 从 `DuelFieldState` 拆出。这些字段只驱动动画播放，不参与对局事实，
/// handler 天然只写本 provider，无需跨写（读 board 的 myController /
/// fieldCards 是为了算出「该给谁播什么」，不写 board）。
@immutable
class DuelEffectState {
  const DuelEffectState({
    this.summonEffectEvent,
    this.summonEffectTick = 0,
    this.drawAnimationEvent,
    this.drawAnimationTick = 0,
    this.deckShuffleTick = 0,
    this.deckShufflePlayer = 0,
    this.extraShuffleTick = 0,
    this.extraShufflePlayer = 0,
    this.selfDeckShuffleTick = 0,
    this.oppDeckShuffleTick = 0,
    this.selfExtraShuffleTick = 0,
    this.oppExtraShuffleTick = 0,
    this.handShuffleTick = 0,
    this.handShufflePlayer = 0,
    this.deckTopRevealTick = 0,
    this.deckTopRevealPlayer = 0,
    this.reverseDeckTick = 0,
    this.reverseDeckPlayer = 0,
    this.setCardShuffleTick = 0,
    this.setCardShuffleKeys = const [],
    this.swapTick = 0,
    this.graveDeckSwapTick = 0,
    this.graveDeckSwapPlayer = 0,
    this.tagSwapTick = 0,
    this.tagSwapPlayer = 0,
    this.matchKillTick = 0,
    this.matchKillValue = 0,
    this.aiNameTick = 0,
    this.aiName = '',
    this.sibylNameTick = 0,
    this.sibylSelfName = '',
    this.sibylOppName = '',
    this.battlePresentation,
    this.inDamageStep = false,
    this.lastSummonKey,
    this.lastAttackFrom,
    this.lastAttackTo,
    this.attackEventId = 0,
  });

  final SummonEffectEvent? summonEffectEvent;
  final int summonEffectTick;

  final DrawAnimationEvent? drawAnimationEvent;
  final int drawAnimationTick;

  final int deckShuffleTick;
  final int deckShufflePlayer;
  final int extraShuffleTick;
  final int extraShufflePlayer;
  final int selfDeckShuffleTick;
  final int oppDeckShuffleTick;
  final int selfExtraShuffleTick;
  final int oppExtraShuffleTick;
  final int handShuffleTick;
  final int handShufflePlayer;

  /// 卡组顶被公开（MSG_DECK_TOP）的动效信号：内容在确认层，
  /// 这里只留「哪一侧、第几次」，播放层按 tick diff 播翻开脉冲。
  final int deckTopRevealTick;
  final int deckTopRevealPlayer;

  /// 整副卡组翻开展示（MSG_REVERSE_DECK）的动效信号。
  final int reverseDeckTick;
  final int reverseDeckPlayer;

  /// 盖放卡随机换位（MSG_SHUFFLE_SET_CARD）的动效信号。
  ///
  /// [setCardShuffleKeys] 是本次被换位的卡位 key：动效要按卡位逐个播，
  /// 所以随 tick 一起带给播放层（内容仍以洗切层的卡位为准）。
  final int setCardShuffleTick;
  final List<String> setCardShuffleKeys;

  /// MSG_SWAP：场上两张卡交换位置的动效信号（无负载，只推「该抖一下」）。
  final int swapTick;

  /// MSG_SWAP_GRAVE_DECK：墓地与卡组交换（谁的一对区域）。
  final int graveDeckSwapTick;
  final int graveDeckSwapPlayer;

  /// MSG_TAG_SWAP：Tag 换人（手牌重排 + 卡组顶公开 + 计数变化）。
  final int tagSwapTick;
  final int tagSwapPlayer;

  /// MSG_MATCH_KILL：对局被服务器终止（value 为原因码）。
  final int matchKillTick;
  final int matchKillValue;

  /// MSG_AI_NAME：对手 AI 名称，落到 HUD 名牌。
  final int aiNameTick;
  final String aiName;

  /// MSG_SIBYL_NAME：神托昵称，替换双方名牌文案。
  final int sibylNameTick;
  final String sibylSelfName;
  final String sibylOppName;

  final BattlePresentation? battlePresentation;
  final bool inDamageStep;

  final String? lastSummonKey;
  final String? lastAttackFrom;
  final String? lastAttackTo;
  final int attackEventId;

  /// 主卡组洗切后的状态迁移：全局 tick/player 与按侧 tick 一起更新。
  ///
  /// [myController] 是 board 字段（判断洗切方是不是我方，决定按侧 tick
  /// 落到 self 还是 opp），由调用方传入——effect 不反向依赖 board。
  DuelEffectState withDeckShuffle(int player, int myController) {
    final isSelf = player == myController;
    return copyWith(
      deckShufflePlayer: player,
      deckShuffleTick: deckShuffleTick + 1,
      selfDeckShuffleTick: isSelf
          ? selfDeckShuffleTick + 1
          : selfDeckShuffleTick,
      oppDeckShuffleTick: isSelf ? oppDeckShuffleTick : oppDeckShuffleTick + 1,
    );
  }

  /// 额外卡组洗切后的状态迁移，语义同 [withDeckShuffle]。
  DuelEffectState withExtraShuffle(int player, int myController) {
    final isSelf = player == myController;
    return copyWith(
      extraShufflePlayer: player,
      extraShuffleTick: extraShuffleTick + 1,
      selfExtraShuffleTick: isSelf
          ? selfExtraShuffleTick + 1
          : selfExtraShuffleTick,
      oppExtraShuffleTick: isSelf
          ? oppExtraShuffleTick
          : oppExtraShuffleTick + 1,
    );
  }

  /// 字段级判等：判等口径与其它子状态一致（见 DuelBoardState.==）。
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelEffectState &&
        other.summonEffectEvent == summonEffectEvent &&
        other.summonEffectTick == summonEffectTick &&
        other.drawAnimationEvent == drawAnimationEvent &&
        other.drawAnimationTick == drawAnimationTick &&
        other.deckShuffleTick == deckShuffleTick &&
        other.deckShufflePlayer == deckShufflePlayer &&
        other.extraShuffleTick == extraShuffleTick &&
        other.extraShufflePlayer == extraShufflePlayer &&
        other.selfDeckShuffleTick == selfDeckShuffleTick &&
        other.oppDeckShuffleTick == oppDeckShuffleTick &&
        other.selfExtraShuffleTick == selfExtraShuffleTick &&
        other.oppExtraShuffleTick == oppExtraShuffleTick &&
        other.handShuffleTick == handShuffleTick &&
        other.handShufflePlayer == handShufflePlayer &&
        other.deckTopRevealTick == deckTopRevealTick &&
        other.deckTopRevealPlayer == deckTopRevealPlayer &&
        other.reverseDeckTick == reverseDeckTick &&
        other.reverseDeckPlayer == reverseDeckPlayer &&
        other.setCardShuffleTick == setCardShuffleTick &&
        listEquals(other.setCardShuffleKeys, setCardShuffleKeys) &&
        other.swapTick == swapTick &&
        other.graveDeckSwapTick == graveDeckSwapTick &&
        other.graveDeckSwapPlayer == graveDeckSwapPlayer &&
        other.tagSwapTick == tagSwapTick &&
        other.tagSwapPlayer == tagSwapPlayer &&
        other.matchKillTick == matchKillTick &&
        other.matchKillValue == matchKillValue &&
        other.aiNameTick == aiNameTick &&
        other.aiName == aiName &&
        other.sibylNameTick == sibylNameTick &&
        other.sibylSelfName == sibylSelfName &&
        other.sibylOppName == sibylOppName &&
        other.battlePresentation == battlePresentation &&
        other.inDamageStep == inDamageStep &&
        other.lastSummonKey == lastSummonKey &&
        other.lastAttackFrom == lastAttackFrom &&
        other.lastAttackTo == lastAttackTo &&
        other.attackEventId == attackEventId;
  }

  @override
  int get hashCode => Object.hashAll([
    summonEffectEvent,
    summonEffectTick,
    drawAnimationEvent,
    drawAnimationTick,
    deckShuffleTick,
    deckShufflePlayer,
    extraShuffleTick,
    extraShufflePlayer,
    selfDeckShuffleTick,
    oppDeckShuffleTick,
    selfExtraShuffleTick,
    oppExtraShuffleTick,
    handShuffleTick,
    handShufflePlayer,
    deckTopRevealTick,
    deckTopRevealPlayer,
    reverseDeckTick,
    reverseDeckPlayer,
    setCardShuffleTick,
    Object.hashAll(setCardShuffleKeys),
    swapTick,
    graveDeckSwapTick,
    graveDeckSwapPlayer,
    tagSwapTick,
    tagSwapPlayer,
    matchKillTick,
    matchKillValue,
    aiNameTick,
    aiName,
    sibylNameTick,
    sibylSelfName,
    sibylOppName,
    battlePresentation,
    inDamageStep,
    lastSummonKey,
    lastAttackFrom,
    lastAttackTo,
    attackEventId,
  ]);
}

/// `copyWith` 的「未传参」哨兵：区分「没传」与「显式传 null」。
const Object _undefined = Object();

extension DuelEffectStateCopy on DuelEffectState {
  DuelEffectState copyWith({
    Object? summonEffectEvent = _undefined,
    int? summonEffectTick,
    Object? drawAnimationEvent = _undefined,
    int? drawAnimationTick,
    int? deckShuffleTick,
    int? deckShufflePlayer,
    int? extraShuffleTick,
    int? extraShufflePlayer,
    int? selfDeckShuffleTick,
    int? oppDeckShuffleTick,
    int? selfExtraShuffleTick,
    int? oppExtraShuffleTick,
    int? handShuffleTick,
    int? handShufflePlayer,
    int? deckTopRevealTick,
    int? deckTopRevealPlayer,
    int? reverseDeckTick,
    int? reverseDeckPlayer,
    int? setCardShuffleTick,
    List<String>? setCardShuffleKeys,
    int? swapTick,
    int? graveDeckSwapTick,
    int? graveDeckSwapPlayer,
    int? tagSwapTick,
    int? tagSwapPlayer,
    int? matchKillTick,
    int? matchKillValue,
    int? aiNameTick,
    String? aiName,
    int? sibylNameTick,
    String? sibylSelfName,
    String? sibylOppName,
    Object? battlePresentation = _undefined,
    bool? inDamageStep,
    Object? lastSummonKey = _undefined,
    Object? lastAttackFrom = _undefined,
    Object? lastAttackTo = _undefined,
    int? attackEventId,
  }) => DuelEffectState(
    summonEffectEvent: identical(summonEffectEvent, _undefined)
        ? this.summonEffectEvent
        : summonEffectEvent as SummonEffectEvent?,
    summonEffectTick: summonEffectTick ?? this.summonEffectTick,
    drawAnimationEvent: identical(drawAnimationEvent, _undefined)
        ? this.drawAnimationEvent
        : drawAnimationEvent as DrawAnimationEvent?,
    drawAnimationTick: drawAnimationTick ?? this.drawAnimationTick,
    deckShuffleTick: deckShuffleTick ?? this.deckShuffleTick,
    deckShufflePlayer: deckShufflePlayer ?? this.deckShufflePlayer,
    extraShuffleTick: extraShuffleTick ?? this.extraShuffleTick,
    extraShufflePlayer: extraShufflePlayer ?? this.extraShufflePlayer,
    selfDeckShuffleTick: selfDeckShuffleTick ?? this.selfDeckShuffleTick,
    oppDeckShuffleTick: oppDeckShuffleTick ?? this.oppDeckShuffleTick,
    selfExtraShuffleTick: selfExtraShuffleTick ?? this.selfExtraShuffleTick,
    oppExtraShuffleTick: oppExtraShuffleTick ?? this.oppExtraShuffleTick,
    handShuffleTick: handShuffleTick ?? this.handShuffleTick,
    handShufflePlayer: handShufflePlayer ?? this.handShufflePlayer,
    deckTopRevealTick: deckTopRevealTick ?? this.deckTopRevealTick,
    deckTopRevealPlayer: deckTopRevealPlayer ?? this.deckTopRevealPlayer,
    reverseDeckTick: reverseDeckTick ?? this.reverseDeckTick,
    reverseDeckPlayer: reverseDeckPlayer ?? this.reverseDeckPlayer,
    setCardShuffleTick: setCardShuffleTick ?? this.setCardShuffleTick,
    setCardShuffleKeys: setCardShuffleKeys ?? this.setCardShuffleKeys,
    swapTick: swapTick ?? this.swapTick,
    graveDeckSwapTick: graveDeckSwapTick ?? this.graveDeckSwapTick,
    graveDeckSwapPlayer: graveDeckSwapPlayer ?? this.graveDeckSwapPlayer,
    tagSwapTick: tagSwapTick ?? this.tagSwapTick,
    tagSwapPlayer: tagSwapPlayer ?? this.tagSwapPlayer,
    matchKillTick: matchKillTick ?? this.matchKillTick,
    matchKillValue: matchKillValue ?? this.matchKillValue,
    aiNameTick: aiNameTick ?? this.aiNameTick,
    aiName: aiName ?? this.aiName,
    sibylNameTick: sibylNameTick ?? this.sibylNameTick,
    sibylSelfName: sibylSelfName ?? this.sibylSelfName,
    sibylOppName: sibylOppName ?? this.sibylOppName,
    battlePresentation: identical(battlePresentation, _undefined)
        ? this.battlePresentation
        : battlePresentation as BattlePresentation?,
    inDamageStep: inDamageStep ?? this.inDamageStep,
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
  );
}
