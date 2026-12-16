import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:duel_room3/field/components/card/card_component.dart';
import 'package:duel_room3/field/components/pile/pile_component.dart';
import 'package:duel_room3/field/components/zone/zone_grid_component.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  PileComponent pileFor(String label) {
    final slots = Field3DLayout.buildSlots(0);
    return PileComponent(
      slot: slots.firstWhere((s) => s.label == label),
      myController: 0,
    );
  }

  test('PileComponent 负责顶牌/叠层/张数，空堆隐藏', () {
    final pile = pileFor('self_grave');
    const top = FieldCard(
      code: 123,
      controller: 0,
      zone: 16,
      sequence: 0,
      position: 1, // 表侧攻击
    );
    pile.applyState(count: 5, top: top);
    expect(pile.topCard, isNotNull);
    expect(pile.topCard!.code, 123);
    expect(pile.topCard!.faceDown, isFalse);
    expect(pile.stackLayerCount, 3);

    // 只剩一张：不铺叠层，顶牌仍在。
    pile.applyState(count: 1, top: top);
    expect(pile.stackLayerCount, 0);
    expect(pile.topCard!.code, 123);

    // 空堆：顶牌隐藏，叠层清空。
    pile.applyState(count: 0);
    expect(pile.topCard, isNull);
    expect(pile.stackLayerCount, 0);

    // 卡组盖放：顶牌只露卡背。
    final deck = pileFor('self_deck');
    const dummy = FieldCard(
      code: 0,
      controller: 0,
      zone: 1,
      sequence: 0,
      position: 2, // 里侧攻击（竖放）
    );
    deck.applyState(count: 31, top: dummy);
    expect(deck.topCard!.faceDown, isTrue);
    expect(deck.stackLayerCount, 3);
  });

  test('PileComponent 自己持有卡组顶公开翻转（含 tick 先到）', () {
    final deck = pileFor('self_deck');
    deck.applyState(count: 20);
    deck.playDeckTopFlip();
    deck.setDeckTop(const DeckTopInfo(code: 89631139, isReversed: true));
    final reveal = deck.deckTopCard;
    expect(reveal, isNotNull);
    expect(reveal!.code, 89631139);
    expect(reveal.isFlipping, isTrue);

    deck.setDeckTop(null);
    expect(deck.deckTopCard, isNull);
  });

  test('ZoneGrid 将牌堆状态交给 PileComponent，纯计数变化也生效', () {
    final grid = ZoneGridComponent(
      slots: Field3DLayout.buildSlots(0),
      myController: 0,
    );
    final cards = <String, FieldCard>{
      '0_4_0': const FieldCard(
        code: 100,
        controller: 0,
        zone: 4,
        sequence: 0,
        position: 1,
      ),
      '0_16_0': const FieldCard(
        code: 123,
        controller: 0,
        zone: 16,
        sequence: 0,
        position: 1,
      ),
    };
    grid.applySnapshot(cards, stackCounts: const {'self_grave': 6});
    expect(grid.at('0_4_0')?.code, 100);
    final graveTop = grid.at('0_16_0');
    expect(graveTop, isA<CardComponent>());
    expect(graveTop!.code, 123);
    expect(grid.occupiedKeys, containsAll(['0_4_0', '0_16_0']));

    // 场上卡完全没 diff，只把墓地清空：牌堆自身也要同步隐藏。
    grid.applySnapshot(cards, stackCounts: const {'self_grave': 0});
    expect(grid.at('0_16_0'), isNull);
    expect(grid.at('0_4_0')?.code, 100);
    expect(grid.occupiedKeys, isNot(contains('0_16_0')));
  });
}
