/// MSG_SELECT_PLACE / MSG_SELECT_DISFIELD 编解码测试。
///
/// 线协议事实（vendored ocgcore playerop.cpp 的 field::select_place）：
/// 两条消息负载一致，都是 `player(u8) + count(u8) + field(u32 LE)`，
/// 只有子消息号不同（18 / 24）。duelink 用两个具体类承载：
/// [MsgSelectPlace] 与 [MsgSelectDisfield]。
library;

import 'dart:typed_data';

import 'package:duelink/duelink.dart';
import 'package:test/test.dart';

void main() {
  group('负载与编码', () {
    test('编码写 player + count + field(uint32 小端)', () {
      const msg = MsgSelectPlace(player: 1, count: 2, field: 0x007f007f);
      expect(msg.encode(), equals(<int>[1, 2, 0x7f, 0x00, 0x7f, 0x00]));
      expect(msg.funcId, MSG_SELECT_PLACE);
    });

    test('解码保留 uint32 高位（P 区掩码）', () {
      // count = 0 → 归一为 1；field = 0x80000000（bit31 为 P 区）。
      final bytes = Uint8List.fromList(<int>[1, 0, 0x00, 0x00, 0x00, 0x80]);
      final msg = MsgSelectPlace.decode(bytes);
      expect(msg.player, 1);
      expect(msg.count, 1);
      expect(msg.field, 0x80000000);
    });

    test('两条消息解码成各自类型', () {
      final bytes = Uint8List.fromList(<int>[0, 1, 0x03, 0x00, 0x00, 0x00]);

      final place = MsgSelectPlace.decode(bytes);
      expect(place, isA<MsgSelectPlace>());
      expect(place.funcId, MSG_SELECT_PLACE);
      expect(place.field, 0x03);

      final disfield = MsgSelectDisfield.decode(bytes);
      expect(disfield, isA<MsgSelectDisfield>());
      expect(disfield.funcId, MSG_SELECT_DISFIELD);
      expect(disfield.field, 0x03);
    });
  });

  group('StocGameMessage 包裹', () {
    test('MSG_SELECT_PLACE：func 头 18，内层是 MsgSelectPlace', () {
      final raw = const StocGameMessage(
        func: MSG_SELECT_PLACE,
        innerMsg: MsgSelectPlace(player: 0, count: 1, field: 0x7f),
      ).encode();
      expect(raw, equals(<int>[MSG_SELECT_PLACE, 0, 1, 0x7f, 0, 0, 0]));

      final decoded = StocGameMessage.decode(raw);
      expect(decoded.func, MSG_SELECT_PLACE);
      expect(decoded.innerMsg, isA<MsgSelectPlace>());
    });

    test('MSG_SELECT_DISFIELD：func 头 24，内层是 MsgSelectDisfield', () {
      final raw = const StocGameMessage(
        func: MSG_SELECT_DISFIELD,
        innerMsg: MsgSelectDisfield(player: 1, count: 1, field: 0x7f),
      ).encode();
      expect(raw, equals(<int>[MSG_SELECT_DISFIELD, 1, 1, 0x7f, 0, 0, 0]));

      final decoded = StocGameMessage.decode(raw);
      expect(decoded.func, MSG_SELECT_DISFIELD);
      expect(decoded.innerMsg, isA<MsgSelectDisfield>());
    });

    test('相邻的 SELECT_PLACE / SELECT_DISFIELD 可连续切分', () {
      final place = const StocGameMessage(
        func: MSG_SELECT_PLACE,
        innerMsg: MsgSelectPlace(player: 0, count: 1, field: 0x01),
      ).encode();
      final disfield = const StocGameMessage(
        func: MSG_SELECT_DISFIELD,
        innerMsg: MsgSelectDisfield(player: 1, count: 1, field: 0x02),
      ).encode();
      final merged = Uint8List.fromList(<int>[...place, ...disfield]);

      final slices = splitGameMessages(merged);
      expect(slices, hasLength(2));
      expect(StocGameMessage.decode(slices[0]).innerMsg, isA<MsgSelectPlace>());
      expect(
        StocGameMessage.decode(slices[1]).innerMsg,
        isA<MsgSelectDisfield>(),
      );
    });
  });
}
