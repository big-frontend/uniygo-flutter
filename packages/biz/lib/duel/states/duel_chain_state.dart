import 'package:flutter/foundation.dart';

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

  const ChainLink({
    required this.code,
    required this.controller,
    required this.zone,
    required this.sequence,
    this.negated = false,
    this.disabled = false,
  });

  ChainLink copyWith({bool? negated, bool? disabled}) {
    return ChainLink(
      code: code,
      controller: controller,
      zone: zone,
      sequence: sequence,
      negated: negated ?? this.negated,
      disabled: disabled ?? this.disabled,
    );
  }
}




/// 连锁状态：连锁链与组建完成标志。
///
/// 从 `DuelFieldState` 拆出。handler 只处理 CHAINING / CHAINED /
/// CHAIN_SOLVING / CHAIN_END / CHAIN_NEGATED / CHAIN_DISABLED。
@immutable
class DuelChainState {
  const DuelChainState({this.chains = const [], this.chainSealed = false});

  final List<ChainLink> chains;

  /// 连锁组建阶段已结束，不再有新的连锁入链（MSG_CHAIN_SOLVING 之后）。
  final bool chainSealed;

  /// 字段级判等：List 按实例判等（口径同 DuelBoardState.==）。
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelChainState &&
        other.chains == chains &&
        other.chainSealed == chainSealed;
  }

  @override
  int get hashCode => Object.hashAll([chains, chainSealed]);
}

extension DuelChainStateCopy on DuelChainState {
  DuelChainState copyWith({List<ChainLink>? chains, bool? chainSealed}) =>
      DuelChainState(
        chains: chains ?? this.chains,
        chainSealed: chainSealed ?? this.chainSealed,
      );
}
