import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room3/field/util/chain_order_map.dart';
import 'package:duelink/duelink.dart'
    show CARD_ZONE_GRAVE, CARD_ZONE_HAND, CARD_ZONE_MZONE, CARD_ZONE_SZONE;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chainNegatedByZoneKey：场内/场地魔法归一化后带无效标记', () {
    final chains = [
      const ChainLink(
        code: 1,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 0,
      ),
      const ChainLink(
        code: 2,
        controller: 1,
        zone: CARD_ZONE_GRAVE,
        sequence: 0,
        negated: true,
      ),
      const ChainLink(
        code: 3,
        controller: 0,
        zone: CARD_ZONE_SZONE,
        sequence: 5,
        disabled: true,
      ),
    ];
    final negated = chainNegatedByZoneKey(chains);
    expect(negated['0_4_0'], isFalse);
    expect(negated['1_16_0'], isTrue);
    expect(negated['0_8_5'], isTrue);
  });

  test('chainNegatedByHandSequence：只收指定 controller 的手牌', () {
    final chains = [
      const ChainLink(
        code: 1,
        controller: 0,
        zone: CARD_ZONE_HAND,
        sequence: 2,
        negated: true,
      ),
      const ChainLink(
        code: 2,
        controller: 1,
        zone: CARD_ZONE_HAND,
        sequence: 2,
      ),
    ];
    final self = chainNegatedByHandSequence(
      chains,
      controller: 0,
      myController: 0,
    );
    final opp = chainNegatedByHandSequence(
      chains,
      controller: 1,
      myController: 0,
    );
    expect(self[2], isTrue);
    expect(opp[2], isFalse);
  });

  test('chainNegatedByPileLabel：按己方/对方侧映射', () {
    final chains = [
      const ChainLink(
        code: 1,
        controller: 0,
        zone: CARD_ZONE_GRAVE,
        sequence: 0,
        negated: true,
      ),
      const ChainLink(
        code: 2,
        controller: 1,
        zone: CARD_ZONE_GRAVE,
        sequence: 0,
      ),
    ];
    final negated = chainNegatedByPileLabel(chains, myController: 0);
    expect(negated['self_grave'], isTrue);
    expect(negated['opp_grave'], isFalse);
  });
}
