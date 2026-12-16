/// 主卡组/额外卡组洗切信号按双方拆分的测试。
///
/// 洗切状态统一归 duelShuffleProvider（DuelShuffleState）：既记录洗切
/// 内容，也推进按侧独立的 tick，供表现层 diff 播放双方各自的洗牌动画。
library;

import 'package:biz/duel/states/duel_shuffle_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DuelShuffleState 洗牌 tick 按侧拆分', () {
    test('双方同帧各洗一次主卡组：两侧 tick 各自 +1', () {
      const state = DuelShuffleState();
      final afterBoth = state
          .withDeckShuffle(0, myController: 0)
          .withDeckShuffle(1, myController: 0);

      expect(afterBoth.selfDeckShuffleTick, 1);
      expect(afterBoth.oppDeckShuffleTick, 1);
    });

    test('同一方连续洗牌只累加自己一侧', () {
      const state = DuelShuffleState();
      final s = state
          .withDeckShuffle(0, myController: 0)
          .withDeckShuffle(0, myController: 0);

      expect(s.selfDeckShuffleTick, 2);
      expect(s.oppDeckShuffleTick, 0);
    });

    test('myController=1 时 self/opp 归属镜像', () {
      const state = DuelShuffleState();
      final s = state.withDeckShuffle(0, myController: 1);

      expect(s.selfDeckShuffleTick, 0);
      expect(s.oppDeckShuffleTick, 1);
    });

    test('兼容字段保留：全局计数与最后洗牌方仍更新', () {
      const state = DuelShuffleState();
      final s = state.withDeckShuffle(1, myController: 0);

      expect(s.deckShuffleCount, 1);
      expect(s.deckShufflePlayer, 1);
    });

    test('额外卡组洗牌同样按侧拆分', () {
      const state = DuelShuffleState();
      final s = state
          .withExtraShuffle(0, myController: 0)
          .withExtraShuffle(1, myController: 0);

      expect(s.selfExtraShuffleTick, 1);
      expect(s.oppExtraShuffleTick, 1);
      expect(s.extraShuffleCount, 2);
      expect(s.extraShufflePlayer, 1);
    });

    test('洗额外不影响洗主卡组的 tick', () {
      const state = DuelShuffleState();
      final s = state.withExtraShuffle(0, myController: 0);

      expect(s.selfDeckShuffleTick, 0);
      expect(s.selfExtraShuffleTick, 1);
    });
  });
}
