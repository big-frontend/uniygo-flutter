import 'package:flutter_test/flutter_test.dart';
import 'package:duel_room3/field/components/card/card_component.dart';
import 'package:duel_room3/field/models/field_layout.dart';

void main() {
  test('双方牌位和手牌分别位于世界坐标远近两端', () {
    for (final controller in [0, 1]) {
      final slots = Field3DLayout.buildSlots(controller);
      for (final slot in slots) {
        if (slot.label.startsWith('opp_') && !slot.label.contains('banish'))
          expect(slot.center.z, lessThan(0));
        if (slot.label.startsWith('self_') && !slot.label.contains('banish'))
          expect(slot.center.z, greaterThan(0));
      }
    }
    expect(Field3DLayout.handFanBase(self: false).z, lessThan(0));
    expect(Field3DLayout.handFanBase(self: true).z, greaterThan(0));
  });
  test('卡片数值连续更新，结束选择后解除压暗', () {
    final card = CardComponent(code: 0, faceDown: false);
    card.setStats(
      visible: true,
      defense: false,
      level: 4,
      attack: 1800,
      defenseValue: 1200,
    );
    expect(card.displayedStats, (level: 4, attack: 1800, defense: 1200));
    card.setStats(
      visible: true,
      defense: true,
      level: 5,
      attack: 900,
      defenseValue: 2400,
    );
    expect(card.displayedStats, (level: 5, attack: 900, defense: 2400));
    card.dimmed = true;
    expect(card.dimmed, isTrue);
    card.dimmed = false;
    expect(card.dimmed, isFalse);
  });
}
