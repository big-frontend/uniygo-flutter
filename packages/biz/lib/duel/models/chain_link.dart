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
