import 'package:duel_room3/field/game/hand_deal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('开局手牌先隐藏，逐张落地，追加抽牌不会提前显示', () {
    final deal = HandDeal()..enqueue(5, 5);
    expect(deal.visible(5), 0);
    for (var i = 0; i < 5; i++) {
      expect(deal.index, i);
      for (var frame = 0; frame < 46; frame++) {
        deal.advance(.01);
      }
      expect(deal.visible(5), i + 1);
      if (i == 1) deal.enqueue(6, 1);
    }
    expect(deal.visible(6), 5);
    for (var frame = 0; frame < 46; frame++) {
      deal.advance(.01);
    }
    expect(deal.active, isFalse);
    expect(deal.visible(6), 6);
  });
}
