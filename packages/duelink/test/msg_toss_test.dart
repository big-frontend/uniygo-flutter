/// MSG_TOSS_COIN / MSG_TOSS_DICE 编解码测试。
///
/// 线协议事实（vendored ocgcore operations.cpp 的 toss_coin / toss_dice）：
/// 两条消息负载一致，都是 `player(u8) + count(u8) + results[count](u8)`，
/// 只有子消息号不同（130 / 131）。duelink 用两个具体类承载：
/// [MsgTossCoin]（0/1）与 [MsgTossDice]（1~6）。
library;

import 'dart:typed_data';

import 'package:duelink/duelink.dart';
import 'package:test/test.dart';

void main() {
  group('负载与编码', () {
    test('count 由 results 推导，编码写 player + count + results', () {
      final coin = const MsgTossCoin(player: 1, results: [1, 0]);
      expect(coin.count, 2);
      expect(coin.funcId, MSG_TOSS_COIN);
      expect(coin.encode(), equals(<int>[1, 2, 1, 0]));

      final dice = const MsgTossDice(player: 1, results: [4, 6]);
      expect(dice.count, 2);
      expect(dice.funcId, MSG_TOSS_DICE);
      expect(dice.encode(), equals(<int>[1, 2, 4, 6]));
    });

    test('解码还原具体类型', () {
      final bytes = Uint8List.fromList(<int>[0, 3, 1, 0, 1]);

      final coin = MsgTossCoin.decode(bytes);
      expect(coin, isA<MsgTossCoin>());
      expect(coin.player, 0);
      expect(coin.count, 3);
      expect(coin.results, equals(<int>[1, 0, 1]));

      final dice = MsgTossDice.decode(bytes);
      expect(dice, isA<MsgTossDice>());
      expect(dice.results, equals(<int>[1, 0, 1]));
    });
  });

  group('StocGameMessage 包裹', () {
    test('抛硬币：func 头 130，内层是 MsgTossCoin', () {
      final raw = const StocGameMessage(
        func: MSG_TOSS_COIN,
        innerMsg: MsgTossCoin(player: 0, results: [1]),
      ).encode();
      expect(raw, equals(<int>[MSG_TOSS_COIN, 0, 1, 1]));

      final decoded = StocGameMessage.decode(raw);
      expect(decoded.func, MSG_TOSS_COIN);
      expect(decoded.innerMsg, isA<MsgTossCoin>());
    });

    test('掷骰子：func 头必须是 131，内层是 MsgTossDice', () {
      final raw = const StocGameMessage(
        func: MSG_TOSS_DICE,
        innerMsg: MsgTossDice(player: 1, results: [2, 4, 6]),
      ).encode();
      expect(raw, equals(<int>[MSG_TOSS_DICE, 1, 3, 2, 4, 6]));

      final decoded = StocGameMessage.decode(raw);
      expect(decoded.func, MSG_TOSS_DICE);
      final inner = decoded.innerMsg;
      expect(inner, isA<MsgTossDice>());
      expect(inner, isNot(isA<MsgTossCoin>()));
      expect((inner as MsgTossDice).player, 1);
      expect(inner.results, equals(<int>[2, 4, 6]));
    });

    test('相邻的硬币/骰子消息可连续切分', () {
      final coin = const StocGameMessage(
        func: MSG_TOSS_COIN,
        innerMsg: MsgTossCoin(player: 0, results: [0]),
      ).encode();
      final dice = const StocGameMessage(
        func: MSG_TOSS_DICE,
        innerMsg: MsgTossDice(player: 1, results: [2, 3]),
      ).encode();
      final merged = Uint8List.fromList(<int>[...coin, ...dice]);

      final slices = splitGameMessages(merged);
      expect(slices, hasLength(2));

      final first = StocGameMessage.decode(slices[0]);
      final second = StocGameMessage.decode(slices[1]);
      expect(first.func, MSG_TOSS_COIN);
      expect(first.innerMsg, isA<MsgTossCoin>());
      expect(second.func, MSG_TOSS_DICE);
      expect(second.innerMsg, isA<MsgTossDice>());
    });
  });
}
