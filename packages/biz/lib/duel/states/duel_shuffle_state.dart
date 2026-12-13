import 'package:duelink/duelink.dart';
import 'package:flutter/foundation.dart';

/// 洗切的**内容**（对局事实）：谁洗了哪个卡组、洗了几次、换过哪些卡位。
///
/// 与「动效」分家：播放粒子/抖动的 tick 在 [DuelEffectState]（纯表现），
/// 本状态只记录洗切发生了什么——和 MSG_DRAW 的划分一致（卡归 board，
/// 抽卡动画归 effect）。
@immutable
class DuelShuffleState {
  const DuelShuffleState({
    this.deckShuffleCount = 0,
    this.deckShufflePlayer = 0,
    this.extraShuffleCount = 0,
    this.extraShufflePlayer = 0,
    this.handShuffleCount = 0,
    this.handShufflePlayer = 0,
    this.setCardShuffleCount = 0,
    this.setCardShuffleZone = 0,
    this.setCardShuffleFrom = const [],
    this.setCardShuffleOverlay = const [],
  });

  /// 主卡组洗切次数与最后一次的触发方。
  final int deckShuffleCount;
  final int deckShufflePlayer;

  /// 额外卡组洗切次数与最后一次的触发方。
  final int extraShuffleCount;
  final int extraShufflePlayer;

  /// 手牌洗切（重排）次数与最后一次的触发方。
  final int handShuffleCount;
  final int handShufflePlayer;

  /// 盖放卡位置随机交换（MSG_SHUFFLE_SET_CARD）次数。
  final int setCardShuffleCount;

  /// 本次洗切的区域（协议 zone 原值：魔陷区 / 怪兽区）。
  ///
  /// 卡位列表里每张卡自带区域，但顶层 zone 是「这次洗的是哪一类」的
  /// 权威语义：写战报、按区域过滤、播不同动效都读它。
  final int setCardShuffleZone;

  /// 交换**前**的卡位（哪些盖卡被换了位置）——内容，供提示/复盘。
  final List<CardLocation> setCardShuffleFrom;

  /// 叠放素材的卡位（同一批交换的 xyz 素材）。
  final List<CardLocation> setCardShuffleOverlay;

  /// 主卡组洗切：次数 +1，记录触发方。
  DuelShuffleState withDeckShuffle(int player) => copyWith(
    deckShuffleCount: deckShuffleCount + 1,
    deckShufflePlayer: player,
  );

  /// 额外卡组洗切。
  DuelShuffleState withExtraShuffle(int player) => copyWith(
    extraShuffleCount: extraShuffleCount + 1,
    extraShufflePlayer: player,
  );

  /// 手牌洗切（重排）。
  DuelShuffleState withHandShuffle(int player) => copyWith(
    handShuffleCount: handShuffleCount + 1,
    handShufflePlayer: player,
  );

  /// 盖放卡换位：次数 +1，记录本批卡位。
  DuelShuffleState withSetCardShuffle({
    required int zone,
    required List<CardLocation> from,
    required List<CardLocation> overlay,
  }) => copyWith(
    setCardShuffleCount: setCardShuffleCount + 1,
    setCardShuffleZone: zone,
    setCardShuffleFrom: from,
    setCardShuffleOverlay: overlay,
  );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelShuffleState &&
        other.deckShuffleCount == deckShuffleCount &&
        other.deckShufflePlayer == deckShufflePlayer &&
        other.extraShuffleCount == extraShuffleCount &&
        other.extraShufflePlayer == extraShufflePlayer &&
        other.handShuffleCount == handShuffleCount &&
        other.handShufflePlayer == handShufflePlayer &&
        other.setCardShuffleCount == setCardShuffleCount &&
        other.setCardShuffleZone == setCardShuffleZone &&
        listEquals(other.setCardShuffleFrom, setCardShuffleFrom) &&
        listEquals(other.setCardShuffleOverlay, setCardShuffleOverlay);
  }

  @override
  int get hashCode => Object.hash(
    deckShuffleCount,
    deckShufflePlayer,
    extraShuffleCount,
    extraShufflePlayer,
    handShuffleCount,
    handShufflePlayer,
    setCardShuffleCount,
    setCardShuffleZone,
    Object.hashAll(setCardShuffleFrom),
    Object.hashAll(setCardShuffleOverlay),
  );
}

/// `copyWith` 的「未传参」哨兵（对齐其它子状态写法）。
const Object _undefined = Object();

extension DuelShuffleStateCopy on DuelShuffleState {
  DuelShuffleState copyWith({
    int? deckShuffleCount,
    int? deckShufflePlayer,
    int? extraShuffleCount,
    int? extraShufflePlayer,
    int? handShuffleCount,
    int? handShufflePlayer,
    int? setCardShuffleCount,
    int? setCardShuffleZone,
    List<CardLocation>? setCardShuffleFrom,
    List<CardLocation>? setCardShuffleOverlay,
  }) => DuelShuffleState(
    deckShuffleCount: deckShuffleCount ?? this.deckShuffleCount,
    deckShufflePlayer: deckShufflePlayer ?? this.deckShufflePlayer,
    extraShuffleCount: extraShuffleCount ?? this.extraShuffleCount,
    extraShufflePlayer: extraShufflePlayer ?? this.extraShufflePlayer,
    handShuffleCount: handShuffleCount ?? this.handShuffleCount,
    handShufflePlayer: handShufflePlayer ?? this.handShufflePlayer,
    setCardShuffleCount: setCardShuffleCount ?? this.setCardShuffleCount,
    setCardShuffleZone: setCardShuffleZone ?? this.setCardShuffleZone,
    setCardShuffleFrom: setCardShuffleFrom ?? this.setCardShuffleFrom,
    setCardShuffleOverlay: setCardShuffleOverlay ?? this.setCardShuffleOverlay,
  );
}