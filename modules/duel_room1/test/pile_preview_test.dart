import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_DECK,
        CARD_ZONE_EXTRA,
        CARD_ZONE_GRAVE,
        CARD_ZONE_REMOVED,
        POS_FACEDOWN,
        POS_FACEUP_ATTACK;
import 'package:duel_room1/field/components/card/card_component.dart';
import 'package:duel_room1/field/components/zone/zone_grid_component.dart';
import 'package:duel_room1/field/components/zone/zone_slot_spec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ZoneSlotSpec specOf(String pileKey) => buildZoneSlotSpecs(0).firstWhere(
    (spec) => spec.pileKey == pileKey,
  );

  group('牌堆顶预览兜底', () {
    test('主卡组有张数时始终返回合成里侧卡', () {
      const board = DuelBoardState(myController: 0, oppDeck: 32);
      final card = specOf('opp_deck').resolveCard(board)!;
      expect(card.code, 0);
      expect(card.zone, CARD_ZONE_DECK);
      expect(card.position, POS_FACEDOWN);
    });

    test('对手额外只有 0 占位时返回里侧占位卡而非空', () {
      const board = DuelBoardState(
        myController: 0,
        oppExtra: 15,
        opponentExtraCodes: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      );
      final card = specOf('opp_extra').resolveCard(board)!;
      expect(card.code, 0);
      expect(card.zone, CARD_ZONE_EXTRA);
      expect(card.position, POS_FACEDOWN);
    });

    test('里侧除外的 0 占位返回里侧占位卡', () {
      const board = DuelBoardState(
        myController: 0,
        oppRemoved: 10,
        opponentRemovedCodes: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      );
      final card = specOf('opp_removed').resolveCard(board)!;
      expect(card.code, 0);
      expect(card.zone, CARD_ZONE_REMOVED);
      expect(card.position, POS_FACEDOWN);
    });

    test('已知卡号的墓地/除外汇总仍然返回表侧卡面', () {
      const board = DuelBoardState(
        myController: 0,
        oppGrave: 1,
        opponentGraveCodes: [70095154],
        selfRemoved: 1,
        selfRemovedCodes: [94145021],
      );
      final grave = specOf('opp_grave').resolveCard(board)!;
      final removed = specOf('self_removed').resolveCard(board)!;
      expect(grave.code, 70095154);
      expect(grave.position, POS_FACEUP_ATTACK);
      expect(removed.code, 94145021);
      expect(removed.position, POS_FACEUP_ATTACK);
    });

    test('张数为 0 时即使有历史占位也不返回牌', () {
      const board = DuelBoardState(
        myController: 0,
        oppRemoved: 0,
        opponentRemovedCodes: [0, 0],
      );
      expect(specOf('opp_removed').resolveCard(board), isNull);
    });

    test('额外卡组里侧占位使用牌堆背面；墓地未知卡使用普通卡背', () {
      final extraCard = CardComponent(width: 66, height: 94);
      ZoneGridComponent.applyFieldCardToCard(
        extraCard,
        const FieldCard(
          code: 0,
          controller: 1,
          zone: CARD_ZONE_EXTRA,
          sequence: 0,
          position: POS_FACEDOWN,
        ),
        isMonster: false,
      );
      expect(extraCard.faceDown, isTrue);
      expect(extraCard.deckTop, isTrue);

      final graveCard = CardComponent(width: 66, height: 94);
      ZoneGridComponent.applyFieldCardToCard(
        graveCard,
        const FieldCard(
          code: 0,
          controller: 1,
          zone: CARD_ZONE_GRAVE,
          sequence: 0,
          position: POS_FACEDOWN,
        ),
        isMonster: false,
      );
      expect(graveCard.faceDown, isTrue);
      expect(graveCard.deckTop, isFalse);
    });
  });
}
