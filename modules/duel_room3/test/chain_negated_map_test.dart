import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room3/field/util/chain_order_map.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_GRAVE,
        CARD_ZONE_HAND,
        CARD_ZONE_MZONE,
        CARD_ZONE_REMOVED,
        CARD_ZONE_SZONE;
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

  test('chainFailureBy*：区分发动被无效与效果被无效，且只收失败环', () {
    const chains = [
      ChainLink(
        code: 1,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 0,
        negated: true,
      ),
      ChainLink(
        code: 2,
        controller: 1,
        zone: CARD_ZONE_HAND,
        sequence: 2,
        disabled: true,
      ),
      ChainLink(
        code: 3,
        controller: 0,
        zone: CARD_ZONE_GRAVE,
        sequence: 0,
        disabled: true,
      ),
      ChainLink(code: 4, controller: 0, zone: CARD_ZONE_MZONE, sequence: 2),
    ];
    final byZone = chainFailureByZoneKey(chains);
    expect(byZone['0_4_0'], ChainFailure.negated);
    expect(byZone.containsKey('0_4_2'), isFalse, reason: '正常环不进失败映射');

    final oppHand = chainFailureByHandSequence(
      chains,
      controller: 1,
      myController: 0,
    );
    expect(oppHand[2], ChainFailure.disabled);
    final selfHand = chainFailureByHandSequence(
      chains,
      controller: 0,
      myController: 0,
    );
    expect(selfHand, isEmpty);

    final byPile = chainFailureByPileLabel(chains, myController: 0);
    expect(byPile['self_grave'], ChainFailure.disabled);
    expect(byPile.containsKey('opp_grave'), isFalse);
  });

  test('除外堆 label 与 3D 槽位一致为 *_banish（CL 与 BAN 都能落位）', () {
    const chains = [
      ChainLink(
        code: 1,
        controller: 0,
        zone: CARD_ZONE_REMOVED,
        sequence: 0,
        negated: true,
      ),
      ChainLink(
        code: 2,
        controller: 1,
        zone: CARD_ZONE_REMOVED,
        sequence: 3,
        disabled: true,
      ),
    ];
    expect(chainOrderByPileLabel(chains, myController: 0), {
      'self_banish': 1,
      'opp_banish': 2,
    });
    expect(chainFailureByPileLabel(chains, myController: 0), {
      'self_banish': ChainFailure.negated,
      'opp_banish': ChainFailure.disabled,
    });
    expect(chainNegatedByPileLabel(chains, myController: 0), {
      'self_banish': true,
      'opp_banish': true,
    });
  });
}
