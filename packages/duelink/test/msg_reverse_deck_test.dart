/// MSG_REVERSE_DECK 编解码测试。
///
/// 线协议事实（ygopro / ocgcore `MSG_REVERSE_DECK`）：
/// `player(u8) + count(u8) + cards[count](u32)`。
/// 曾经这个类没有字段、decode 直接丢弃负载，导致「谁的卡组翻了几张」
/// 无从提示；这里锁定负载解析。
library;

import 'dart:typed_data';

import 'package:duelink/duelink.dart';
import 'package:test/test.dart';

void main() {
  group('MsgReverseDeck 负载', () {
    test('编码写 player + count + cards(u32 each)', () {
      const msg = MsgReverseDeck(player: 1, count: 2, cards: [0x11223344, 0x55667788]);
      expect(msg.funcId, MSG_REVERSE_DECK);
      expect(
        msg.encode(),
        equals(<int>[
          1, 2, // player, count
          0x44, 0x33, 0x22, 0x11, // 小端 u32
          0x88, 0x77, 0x66, 0x55,
        ]),
      );
    });

    test('解码还原 player / count / cards', () {
      final bytes = Uint8List.fromList(<int>[
        0, 3, // player=0, count=3
        0x11, 0x11, 0x11, 0x11,
        0x22, 0x22, 0x22, 0x22,
        0x33, 0x33, 0x33, 0x33,
      ]);
      final msg = MsgReverseDeck.decode(bytes);
      expect(msg.player, 0);
      expect(msg.count, 3);
      expect(msg.cards, equals(<int>[0x11111111, 0x22222222, 0x33333333]));
    });

    test('空卡组：count=0 时不读多余字节', () {
      final msg = MsgReverseDeck.decode(Uint8List.fromList(<int>[1, 0]));
      expect(msg.player, 1);
      expect(msg.count, 0);
      expect(msg.cards, isEmpty);
    });
  });
}