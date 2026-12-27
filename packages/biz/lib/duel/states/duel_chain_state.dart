import 'package:flutter/foundation.dart';

/// 连锁失败类型（互斥展示口径）：
/// - [negated]：发动被无效（MSG_CHAIN_NEGATED），这一环不进入处理；
/// - [disabled]：效果被无效（MSG_CHAIN_DISABLED），仍占连锁位但处理无效。
enum ChainFailure { negated, disabled }

extension ChainLinkFailure on ChainLink {
  /// null = 正常；发动被无效优先于效果被无效。
  ChainFailure? get failure {
    if (negated) return ChainFailure.negated;
    if (disabled) return ChainFailure.disabled;
    return null;
  }
}

/// 连锁链上的一环（发动的卡及其位置）。
class ChainLink {
  final int code;
  final int controller;
  final int zone;
  final int sequence;

  /// 该连锁被无效（MSG_CHAIN_NEGATED）。
  final bool negated;

  /// 该连锁的效果被无效（MSG_CHAIN_DISABLED）。
  final bool disabled;

  /// 这一环已处理完（MSG_CHAIN_SOLVED）。
  final bool solved;

  /// 效果不处理（例如永续/场地/装备魔法·陷阱在自身结算前被破坏或离场）。
  /// 这不是“发动无效”或“效果无效”，单独保留用于提示与展示。
  final bool notResolved;

  const ChainLink({
    required this.code,
    required this.controller,
    required this.zone,
    required this.sequence,
    this.negated = false,
    this.disabled = false,
    this.solved = false,
    this.notResolved = false,
  });

  ChainLink copyWith({
    bool? negated,
    bool? disabled,
    bool? solved,
    bool? notResolved,
  }) {
    return ChainLink(
      code: code,
      controller: controller,
      zone: zone,
      sequence: sequence,
      negated: negated ?? this.negated,
      disabled: disabled ?? this.disabled,
      solved: solved ?? this.solved,
      notResolved: notResolved ?? this.notResolved,
    );
  }
}




/// 连锁状态：连锁链与组建完成标志。
///
/// 从 `DuelFieldState` 拆出。handler 只处理 CHAINING / CHAINED /
/// CHAIN_SOLVING / CHAIN_END / CHAIN_NEGATED / CHAIN_DISABLED。
@immutable
class DuelChainState {
  const DuelChainState({
    this.chains = const [],
    this.chainSealed = false,
    this.solvingIndex,
  });

  final List<ChainLink> chains;

  /// 连锁组建阶段已结束，不再有新的连锁入链（MSG_CHAIN_SOLVING 之后）。
  final bool chainSealed;

  /// 正在处理的链环下标（0 起，MSG_CHAIN_SOLVING）；null = 不在结算中。
  ///
  /// 逆序结算：先处理最大 CL，逐环减到 CL1，进度由 handleChainSolving /
  /// handleChainSolved 维护，供连锁栈面板高亮当前环、区分已结算/待处理。
  final int? solvingIndex;

  /// 字段级判等：List 按实例判等（口径同 DuelBoardState.==）。
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelChainState &&
        other.chains == chains &&
        other.chainSealed == chainSealed &&
        other.solvingIndex == solvingIndex;
  }

  @override
  int get hashCode => Object.hashAll([chains, chainSealed, solvingIndex]);
}

extension DuelChainStateCopy on DuelChainState {
  DuelChainState copyWith({
    List<ChainLink>? chains,
    bool? chainSealed,
    int? solvingIndex,
    bool clearSolving = false,
  }) => DuelChainState(
    chains: chains ?? this.chains,
    chainSealed: chainSealed ?? this.chainSealed,
    solvingIndex: clearSolving ? null : (solvingIndex ?? this.solvingIndex),
  );
}
