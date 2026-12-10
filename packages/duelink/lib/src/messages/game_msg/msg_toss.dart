import 'dart:typed_data';
import '../../constants.dart';
import '../../protocol/buffer_io.dart';

/// 抛硬币 / 掷骰子结果的公共负载（[MsgTossCoin] / [MsgTossDice] 的基类）。
///
/// 两条消息的线格式完全一致（对照 vendored ocgcore `operations.cpp` 的
/// `field::toss_coin()` / `field::toss_dice()`）：
///
/// | 偏移 | 大小 | 类型    | 说明                                  |
/// |------|------|---------|---------------------------------------|
/// | 0x00 | 1    | uint8   | 玩家（0 或 1）                        |
/// | 0x01 | 1    | uint8   | `count`：结果个数                     |
/// | ...  | n    | uint8[] | 每次结果（含义见各子类）               |
///
/// 只有子消息号不同，因此负载与编码在此共用；语义由两个 final 子类区分：
/// [MsgTossCoin]（0=反面 / 1=正面）与 [MsgTossDice]（1~6）。
sealed class MsgToss {
  final int player;

  /// 每次的结果，含义由子类定义。
  final List<int> results;

  const MsgToss({required this.player, required this.results});

  /// 子消息号：[MSG_TOSS_COIN] 或 [MSG_TOSS_DICE]。
  int get funcId;

  /// 结果个数，即线格式中的 `count` 字节（由 [results] 推导，避免两处真相）。
  int get count => results.length;

  Uint8List encode() {
    final w = BufferWriter();
    w.writeUint8(player);
    w.writeUint8(results.length);
    for (final r in results) {
      w.writeUint8(r);
    }
    return w.toBytes();
  }

  /// 读取公共负载（player + count + results），供子类 decode 复用。
  static ({int player, List<int> results}) _readPayload(Uint8List data) {
    final r = BufferReader(data);
    final player = r.readUint8();
    final count = r.readUint8();
    final results = <int>[];
    for (int i = 0; i < count; i++) {
      results.add(r.readUint8());
    }
    return (player: player, results: results);
  }
}

/// MSG_TOSS_COIN (0x82) — 抛硬币结果，每项 0=反面、1=正面。
final class MsgTossCoin extends MsgToss {
  const MsgTossCoin({required super.player, required super.results});

  @override
  int get funcId => MSG_TOSS_COIN;

  static MsgTossCoin decode(Uint8List data) {
    final payload = MsgToss._readPayload(data);
    return MsgTossCoin(player: payload.player, results: payload.results);
  }

  @override
  String toString() =>
      'MsgTossCoin(player:$player count:$count results:$results)';
}

/// MSG_TOSS_DICE (0x83) — 掷骰子结果，每项为骰面（1~6）。
final class MsgTossDice extends MsgToss {
  const MsgTossDice({required super.player, required super.results});

  @override
  int get funcId => MSG_TOSS_DICE;

  static MsgTossDice decode(Uint8List data) {
    final payload = MsgToss._readPayload(data);
    return MsgTossDice(player: payload.player, results: payload.results);
  }

  @override
  String toString() =>
      'MsgTossDice(player:$player count:$count results:$results)';
}
