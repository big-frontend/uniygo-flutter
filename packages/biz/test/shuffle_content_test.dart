/// 洗切内容（[DuelShuffleState]）测试。
///
/// 分工约定：洗切「内容」归 shuffle provider（谁洗了哪个卡组、第几次、
/// 翻开了哪些卡）；粒子/抖动的「动效」tick 归 effect provider。
/// 本文件只测内容状态迁移，动效 tick 见 deck_shuffle_tick_test.dart。
library;

import 'package:biz/duel/states/duel_shuffle_state.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DuelShuffleState 洗切内容', () {
    test('主卡组洗切：次数 +1 并记录触发方', () {
      const state = DuelShuffleState();
      final s = state.withDeckShuffle(1);
      expect(s.deckShuffleCount, 1);
      expect(s.deckShufflePlayer, 1);
      expect(s.extraShuffleCount, 0);
      expect(s.handShuffleCount, 0);
    });

    test('额外卡组与手牌洗切互不干扰', () {
      const state = DuelShuffleState();
      final s = state.withExtraShuffle(0).withHandShuffle(1);
      expect(s.extraShuffleCount, 1);
      expect(s.extraShufflePlayer, 0);
      expect(s.handShuffleCount, 1);
      expect(s.handShufflePlayer, 1);
      expect(s.deckShuffleCount, 0);
    });

    test('连续洗切累计次数，last player 跟随最后一次', () {
      const state = DuelShuffleState();
      final s = state.withDeckShuffle(0).withDeckShuffle(1).withDeckShuffle(1);
      expect(s.deckShuffleCount, 3);
      expect(s.deckShufflePlayer, 1);
    });

    test('盖放卡换位：记录交换前卡位与次数', () {
      const state = DuelShuffleState();
      final s = state.withSetCardShuffle(
        zone: CARD_ZONE_SZONE,
        from: const [
          CardLocation(controller: 0, location: CARD_ZONE_SZONE, sequence: 0),
          CardLocation(controller: 0, location: CARD_ZONE_SZONE, sequence: 1),
        ],
        overlay: const [],
      );
      expect(s.setCardShuffleCount, 1);
      expect(s.setCardShuffleZone, CARD_ZONE_SZONE);
      expect(s.setCardShuffleFrom, hasLength(2));
      expect(s.setCardShuffleFrom.first.sequence, 0);
      expect(s.setCardShuffleOverlay, isEmpty);
      // 与其它洗切互不干扰。
      expect(s.deckShuffleCount, 0);
      expect(s.handShuffleCount, 0);
    });

    test('判等：计数与触发方相同则相等', () {
      const a = DuelShuffleState();
      const b = DuelShuffleState();
      expect(a, equals(b));
      expect(a.withDeckShuffle(0), isNot(equals(b.withDeckShuffle(1))));
    });
  });
}