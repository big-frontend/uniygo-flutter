import 'dart:typed_data';
import '../../constants.dart';
import '../../model/move_reason.dart';
import '../../protocol/buffer_io.dart';

/// MSG_MOVE (0x32) — 卡牌移动通知。
///
/// 通知客户端某张卡从一个位置移动到另一个位置，并携带移动原因位掩码。
class MsgMove {
  final int code;
  final CardLocation from;
  final CardLocation to;
  final int reason;

  const MsgMove({
    required this.code,
    required this.from,
    required this.to,
    required this.reason,
  });

  /// 来源区域是否为场上（怪兽/魔陷/融合/灵摆区）。
  bool get fromField => isFieldCardLocation(from.location);

  /// 目的区域是否为场上。
  bool get toField => isFieldCardLocation(to.location);

  /// 是否带有值得写入战报/提示的离场原因。
  bool get hasNotableMoveReason => reason.hasNotableMoveReason;

  /// 场上的卡被破坏时的分类；非场上来源、叠放移动或未带破坏位时为 null。
  CardDestroyKind? get destroyKind =>
      from.isOverlay ? null : reason.destroyKind;

  bool get isDestroyed => destroyKind != null;

  bool get isBattleDestroyed => destroyKind == CardDestroyKind.battle;

  bool get isEffectDestroyed => destroyKind == CardDestroyKind.effect;

  int get funcId => MSG_MOVE;

  Uint8List encode() {
    final w = BufferWriter();
    w.writeUint32(code);
    w.writeCardLocation(from);
    w.writeCardLocation(to);
    w.writeUint32(reason);
    return w.toBytes();
  }

  static MsgMove decode(Uint8List data) {
    final r = BufferReader(data);
    return MsgMove(
      code: r.readUint32(),
      from: r.readCardLocation(),
      to: r.readCardLocation(),
      reason: r.readUint32(),
    );
  }

  @override
  String toString() => 'MsgMove(code:$code from:$from to:$to reason:$reason)';
}
