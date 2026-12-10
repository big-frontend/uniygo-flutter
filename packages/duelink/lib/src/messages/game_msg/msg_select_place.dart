import 'dart:typed_data';
import '../../constants.dart';
import '../../protocol/buffer_io.dart';

/// MSG_SELECT_PLACE (0x12) / MSG_SELECT_DISFIELD (0x18) 的公共负载。
///
/// 两条消息的线格式完全一致（对照 vendored ocgcore `playerop.cpp`
/// `field::select_place()`：先写 func，再写 playerid / count / flag）：
///
/// | 偏移 | 大小 | 类型   | 说明                                       |
/// |------|------|--------|--------------------------------------------|
/// | 0x00 | 1    | uint8  | 玩家（0 或 1）                              |
/// | 0x01 | 1    | uint8  | `count`：本次要选的位置数（0 按 1 处理）     |
/// | 0x02 | 4    | uint32 | `field`：区域位图，置位 = 该区域不可选       |
///
/// 位图布局与核心一致：`bit = sequence + (player == 本消息玩家 ? 0 : 16) +
/// (怪兽区 ? 0 : 8)`；两级 P 区在 bit14-15 / bit30-31。
///
/// 只有子消息号不同，语义由两个 final 子类区分：
/// [MsgSelectPlace]（从可用区域中选）与 [MsgSelectDisfield]（展示禁用区域）。
sealed class MsgSelectZone {
  final int player;

  /// 本次要选的位置数；解码时 0 归一为 1（核心 `max(1, count)` 同款兜底）。
  final int count;

  /// 区域位图：置位表示该区域不可选（核心回包校验 `sel & flag` 即重试）。
  final int field;

  const MsgSelectZone({
    required this.player,
    required this.count,
    required this.field,
  });

  /// 子消息号：[MSG_SELECT_PLACE] 或 [MSG_SELECT_DISFIELD]。
  int get funcId;

  Uint8List encode() {
    final w = BufferWriter();
    w.writeUint8(player);
    w.writeUint8(count);
    w.writeUint32(field);
    return w.toBytes();
  }

  /// 读取公共负载（player + count + field），供子类 decode 复用。
  static ({int player, int count, int field}) _readPayload(Uint8List data) {
    final r = BufferReader(data);
    final player = r.readUint8();
    var count = r.readUint8();
    if (count == 0) count = 1;
    final field = r.readUint32();
    return (player: player, count: count, field: field);
  }
}

/// MSG_SELECT_PLACE (0x12) — 从可用区域中选择放置位置。
final class MsgSelectPlace extends MsgSelectZone {
  const MsgSelectPlace({
    required super.player,
    required super.count,
    required super.field,
  });

  @override
  int get funcId => MSG_SELECT_PLACE;

  static MsgSelectPlace decode(Uint8List data) {
    final payload = MsgSelectZone._readPayload(data);
    return MsgSelectPlace(
      player: payload.player,
      count: payload.count,
      field: payload.field,
    );
  }

  @override
  String toString() =>
      'MsgSelectPlace(player:$player count:$count field:$field)';
}

/// MSG_SELECT_DISFIELD (0x18) — 禁用区域位图（哪些格子不可选）。
final class MsgSelectDisfield extends MsgSelectZone {
  const MsgSelectDisfield({
    required super.player,
    required super.count,
    required super.field,
  });

  @override
  int get funcId => MSG_SELECT_DISFIELD;

  static MsgSelectDisfield decode(Uint8List data) {
    final payload = MsgSelectZone._readPayload(data);
    return MsgSelectDisfield(
      player: payload.player,
      count: payload.count,
      field: payload.field,
    );
  }

  @override
  String toString() =>
      'MsgSelectDisfield(player:$player count:$count field:$field)';
}
