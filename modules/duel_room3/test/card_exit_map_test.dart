/// 离场去向纯函数的单测：同帧多张离场（Link 素材）必须有各自的轨迹。
library;

import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:duel_room3/field/components/card/card_state.dart';
import 'package:duel_room3/field/util/card_exit_map.dart';
import 'package:duelink/duelink.dart'
    show CARD_ZONE_EXTRA, CARD_ZONE_GRAVE, CARD_ZONE_MZONE;
import 'package:flutter_test/flutter_test.dart';

FieldCard fieldCard(int code, int controller, int zone, int sequence) =>
    FieldCard(
      code: code,
      controller: controller,
      zone: zone,
      sequence: sequence,
    );

void main() {
  group('离场去向', () {
    test('Link 召唤：两张素材同帧送墓，事件只剩最后一条也都有墓地轨迹', () {
      const self = 1;
      final prev = DuelBoardState(
        myController: self,
        fieldCards: {
          '1_4_0': fieldCard(70095154, self, CARD_ZONE_MZONE, 0),
          '1_4_1': fieldCard(19715246, self, CARD_ZONE_MZONE, 1),
          '1_4_2': fieldCard(70095154, self, CARD_ZONE_MZONE, 2),
        },
        selfGraveCodes: const [],
        cardMoveTick: 0,
      );
      // 素材先送墓（墓地里新增两个码），随后是 Link 怪兽落 EMZ 的消息，
      // biz 的 cardMoveEvent 只保留最后一条（额外卡组 → 场上）。
      final next = DuelBoardState(
        myController: self,
        fieldCards: {
          '1_4_0': fieldCard(70095154, self, CARD_ZONE_MZONE, 0),
          '1_4_6': fieldCard(46724542, self, CARD_ZONE_MZONE, 6),
        },
        selfGraveCodes: const [19715246, 70095154],
        cardMoveEvent: const CardMoveEvent(
          id: 2,
          code: 46724542,
          fromController: self,
          fromLocation: CARD_ZONE_EXTRA,
          fromSequence: 0,
          toController: self,
          toLocation: CARD_ZONE_MZONE,
          toSequence: 6,
        ),
        cardMoveTick: 2,
      );

      final exits = exitDestinationsOf(prev, next);
      expect(exits, {'1_4_1': CardExit.grave, '1_4_2': CardExit.grave});
    });

    test('单条移动事件仍优先：送墓的卡有自己的墓地轨迹', () {
      final prev = DuelBoardState(
        myController: 1,
        fieldCards: {'1_4_2': fieldCard(35199656, 1, CARD_ZONE_MZONE, 2)},
      );
      final next = DuelBoardState(
        myController: 1,
        fieldCards: const {},
        selfGraveCodes: const [35199656],
        cardMoveEvent: const CardMoveEvent(
          id: 1,
          code: 35199656,
          fromController: 1,
          fromLocation: CARD_ZONE_MZONE,
          fromSequence: 2,
          toController: 1,
          toLocation: CARD_ZONE_GRAVE,
          toSequence: 0,
        ),
        cardMoveTick: 1,
      );

      expect(exitDestinationsOf(prev, next), {'1_4_2': CardExit.grave});
    });

    test('墓地已有同码卡时，再送一张同码仍然算出轨迹', () {
      final prev = DuelBoardState(
        myController: 1,
        fieldCards: {'1_4_3': fieldCard(70095154, 1, CARD_ZONE_MZONE, 3)},
        selfGraveCodes: const [70095154],
      );
      final next = DuelBoardState(
        myController: 1,
        fieldCards: const {},
        selfGraveCodes: const [70095154, 70095154],
      );

      expect(exitDestinationsOf(prev, next), {'1_4_3': CardExit.grave});
    });

    test('回手 / 除外等没有专门轨迹的去向不出现在结果里', () {
      final prev = DuelBoardState(
        myController: 1,
        fieldCards: {'1_4_1': fieldCard(19715246, 1, CARD_ZONE_MZONE, 1)},
      );
      final next = DuelBoardState(myController: 1, fieldCards: const {});

      expect(exitDestinationsOf(prev, next), isEmpty);
    });
  });
}
