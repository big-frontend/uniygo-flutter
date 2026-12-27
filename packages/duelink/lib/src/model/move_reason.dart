import '../constants.dart';

/// `MSG_MOVE.reason` 位标志（与 ocgcore `REASON_*` 对齐）。
///
/// 协议里的 reason 是位掩码，可同时包含多个标志（例如效果破坏 =
/// `MoveReason.effect | MoveReason.destroy`）。上层直接使用
/// `msg.reason` 上的 [MoveReasonBits] 语义 getter（或 [MsgMove.destroyKind]），
/// 不要在各层重复定义常量/枚举。
enum MoveReason {
  destroy(0x1),
  release(0x2),
  material(0x8),
  battle(0x20),
  effect(0x40),
  cost(0x80),
  discard(0x4000),
  returned(0x20000),
  fusion(0x40000),
  synchro(0x80000),
  ritual(0x100000),
  xyz(0x200000),
  link(0x10000000);

  const MoveReason(this.value);

  /// 该原因在 `MSG_MOVE.reason` 位掩码中的原始位值。
  final int value;

  /// 直接作为位掩码使用：`MoveReason.destroy | MoveReason.battle`。
  int operator |(MoveReason other) => value | other.value;

  /// 给定的原始 reason 是否包含本位。
  bool inMask(int mask) => (mask & value) != 0;

  /// 该区域是否是场上区域（怪兽/魔陷/融合/灵摆区）。
  static bool isFieldLocation(int location) =>
      (location &
          (CARD_ZONE_MZONE |
              CARD_ZONE_SZONE |
              CARD_ZONE_FZONE |
              CARD_ZONE_PZONE)) !=
      0;
}

/// 卡被破坏时的分类（与「发动无效 / 效果无效」无关）。
///
/// 不按来源区域区分：场上、手牌发动的卡都可能被破坏。
enum CardDestroyKind { effect, battle, cost, other }

/// 该位置是否是场上区域（怪兽/魔陷/融合/灵摆区）。
bool isFieldCardLocation(int location) =>
    MoveReason.isFieldLocation(location);

/// 挂在 `MSG_MOVE.reason` 原始 int 上的语义判断扩展。
extension MoveReasonBits on int {
  bool hasMoveReason(MoveReason reason) => reason.inMask(this);

  bool get hasDestroyReason => hasMoveReason(MoveReason.destroy);
  bool get hasEffectReason => hasMoveReason(MoveReason.effect);
  bool get hasBattleReason => hasMoveReason(MoveReason.battle);
  bool get hasCostReason => hasMoveReason(MoveReason.cost);
  bool get hasReleaseReason => hasMoveReason(MoveReason.release);
  bool get hasDiscardReason => hasMoveReason(MoveReason.discard);
  bool get hasReturnedReason => hasMoveReason(MoveReason.returned);

  /// 是否作为融合/同调/仪式/超量/连接素材离场。
  bool get hasMaterialReason =>
      hasMoveReason(MoveReason.material) ||
      hasMoveReason(MoveReason.fusion) ||
      hasMoveReason(MoveReason.synchro) ||
      hasMoveReason(MoveReason.ritual) ||
      hasMoveReason(MoveReason.xyz) ||
      hasMoveReason(MoveReason.link);

  /// 是否带有值得写入战报/提示的离场原因
  /// （破坏、解放、素材、丢弃、返回、代价）。
  bool get hasNotableMoveReason =>
      hasDestroyReason ||
      hasReleaseReason ||
      hasMaterialReason ||
      hasDiscardReason ||
      hasReturnedReason ||
      hasCostReason;

  /// 根据 reason 判断破坏类型；未带破坏位返回 null。
  ///
  /// 不限制来源区域：手牌发动的卡被破坏同样算破坏。
  CardDestroyKind? get destroyKind {
    if (!hasDestroyReason) return null;
    if (hasBattleReason) return CardDestroyKind.battle;
    if (hasEffectReason) return CardDestroyKind.effect;
    if (hasCostReason) return CardDestroyKind.cost;
    return CardDestroyKind.other;
  }
}
