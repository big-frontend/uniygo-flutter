/// 场上「可发动」红点的取数口径：只收怪兽区 / 魔陷区。
///
/// 手牌曾经也点红点（手卡效果/速攻魔法），后来因为常驻操作提示条已经写明
/// 「发动 N」而移除；这里用一条用例钉住「手牌不参与」。
library;

import 'package:biz/duel/states/select_state.dart';
import 'package:biz/util/idle_activation.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_test/flutter_test.dart';

IdleAction idleAction({
  required IdleCmdType type,
  required int sequence,
  required int code,
  int controller = 1,
  int location = CARD_ZONE_MZONE,
  int locationSequence = 0,
}) => IdleAction(
  type: type,
  sequence: sequence,
  code: code,
  controller: controller,
  location: location,
  locationSequence: locationSequence,
  position: 0,
);

void main() {
  group('activatableFieldKeys', () {
    test('怪兽区 / 魔陷区都收，按 controller_zone_sequence 出 key', () {
      final select = SelectState(
        selectedIdleActions: [
          idleAction(
            type: IdleCmdType.activate,
            sequence: 0x50000,
            code: 90885155,
            location: CARD_ZONE_MZONE,
            locationSequence: 2,
          ),
          idleAction(
            type: IdleCmdType.activate,
            sequence: 0x50001,
            code: 65518099,
            controller: 0,
            location: CARD_ZONE_SZONE,
            locationSequence: 0,
          ),
        ],
      );

      expect(activatableFieldKeys(select), {'1_4_2', '0_8_0'});
    });

    test('非 activate 项（召唤/盖放等）不算', () {
      final select = SelectState(
        selectedIdleActions: [
          idleAction(
            type: IdleCmdType.summon,
            sequence: 0,
            code: 1142880,
            locationSequence: 4,
          ),
        ],
      );
      expect(activatableFieldKeys(select), isEmpty);
    });

    test('手牌不在场上红点口径里（手牌提示改由常驻操作条承担）', () {
      final select = SelectState(
        selectedIdleActions: [
          idleAction(
            type: IdleCmdType.activate,
            sequence: 0x50000,
            code: 1142880,
            location: CARD_ZONE_HAND,
            locationSequence: 3,
          ),
        ],
      );
      expect(activatableFieldKeys(select), isEmpty);
    });
  });
}
