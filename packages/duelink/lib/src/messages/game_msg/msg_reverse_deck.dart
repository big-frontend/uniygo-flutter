import 'dart:typed_data';
import '../../constants.dart';
import '../../protocol/buffer_io.dart';

/// MSG_REVERSE_DECK (0x25) — 卡组翻面展示。
///
/// 引擎把某位玩家的整副卡组按当前顺序翻开展示（如「翻转卡组」类效果）。
/// 有线格式：`player(u8) + count(u8) + cards(count * u32)`。
///
/// 客户端只用来提示「谁的卡组被翻了几张」：牌序仍由服务端维护，
/// 本地不落地这些卡密（避免与 MSG_SHUFFLE_DECK 后的真实牌序冲突）。
class MsgReverseDeck {
  /// 卡组所属玩家（0/1）。
  final int player;

  /// 被翻转展示的卡片数量。
  final int count;

  /// 按当前卡组顺序排列的卡密（仅用于提示/日志，不参与牌堆建模）。
  final List<int> cards;

  const MsgReverseDeck({
    required this.player,
    this.count = 0,
    this.cards = const [],
  });

  int get funcId => MSG_REVERSE_DECK;

  Uint8List encode() {
    final w = BufferWriter();
    w.writeUint8(player);
    w.writeUint8(count);
    for (final code in cards) {
      w.writeUint32(code);
    }
    return w.toBytes();
  }

  static MsgReverseDeck decode(Uint8List data) {
    final r = BufferReader(data);
    final player = r.readUint8();
    final count = r.readUint8();
    return MsgReverseDeck(
      player: player,
      count: count,
      cards: r.readUint32List(count),
    );
  }

  @override
  String toString() => 'MsgReverseDeck(player:$player count:$count)';
}
