/// CardComponent（Flame 卡体）与卡槽转译的契约测试。
///
/// 卡体是**纯 UI**：不依赖游戏实例、不判断游戏逻辑，只把外部状态
/// 画成「这张卡」。这里锁住「未挂载也安全」与「场上卡层把快照转成卡面状态」
/// 两条边界，避免卡体再次退化成各容器各画一套。
library;

import 'dart:ui' as ui;

import 'package:biz/duel/states/field_card.dart';
import 'package:duel_room1/field/components/card/card_component.dart';
import 'package:duel_room1/field/components/zone/zone_grid_component.dart';
import 'package:duel_room1/field/components/hand_bar/hand.dart';
import 'package:duel_room1/field/components/zone/slot_component.dart';
import 'package:duel_room1/field/components/zone/zone_slot_spec.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/field/models/flame_field_snapshot.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_DECK,
        CARD_ZONE_MZONE,
        CARD_ZONE_SZONE,
        DuelPhase,
        POS_DEFENSE,
        POS_FACEUP_ATTACK,
        POS_FACEDOWN;
import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 直接调用 render（未挂载、无游戏实例）验证绘制路径不抛异常。
void _render(CardComponent card) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  card.render(canvas);
  recorder.endRecording().dispose();
}

void main() {
  group('CardComponent（纯 UI）', () {
    testWidgets('未挂载即可接收全部状态并完成绘制', (tester) async {
      final card = CardComponent(width: 66, height: 94);
      card
        ..setFace(code: 1001, faceDown: false)
        ..rotated = true
        ..setStats(
          visible: true,
          defense: true,
          attack: 1500,
          defenseValue: 1200,
        )
        ..chainSequence = 3
        ..alert = true
        ..count = 5
        ..setBorder(color: const Color(0xFF00F0FF), width: 2)
        ..dimmed = true
        ..opacity = 0.5;

      expect(card.code, 1001);
      expect(card.faceDown, isFalse);
      expect(card.rotated, isTrue);
      expect(card.alert, isTrue);
      expect(card.count, 5);
      expect(card.opacity, 0.5);
      expect(card.size.x, 66);
      expect(card.size.y, 94);

      expect(() => _render(card), returnsNormally);
    });

    testWidgets('里侧画卡背、卡组顶卡画卡组背都不抛异常', (tester) async {
      final normalBack = CardComponent(width: 66, height: 94);
      normalBack.setFace(code: 0, faceDown: true);
      expect(() => _render(normalBack), returnsNormally);

      final deckTop = CardComponent(width: 66, height: 94);
      deckTop.setFace(code: 0, faceDown: true, deckTop: true);
      expect(deckTop.deckTop, isTrue);
      expect(() => _render(deckTop), returnsNormally);
    });

    testWidgets('卡面/角标/描边状态变化幂等，重复设置不抛异常', (tester) async {
      final card = CardComponent(width: 64, height: 90);
      for (var i = 0; i < 3; i++) {
        card
          ..setFace(code: 1001, faceDown: false)
          ..setStats(visible: true, defense: false, attack: 1000)
          ..chainSequence = 1
          ..count = 2
          ..setBorder(color: const Color(0xFFFFD700), width: 1.5)
          ..dimmed = false;
        expect(() => _render(card), returnsNormally);
      }
    });

    testWidgets('opacity 收敛到 0~1（OpacityProvider 契约）', (tester) async {
      final card = CardComponent(width: 64, height: 90);
      card.opacity = -1;
      expect(card.opacity, 0);
      card.opacity = 2;
      expect(card.opacity, 1);
    });

    testWidgets('bodyVisible=false 时只画角标（空槽位复用同一组件）', (tester) async {
      final card = CardComponent(width: 66, height: 94)
        ..setBodyVisible(false)
        ..chainSequence = 1
        ..count = 3;
      expect(card.bodyVisible, isFalse);
      expect(() => _render(card), returnsNormally);
    });
  });

  testWidgets('场地快照含卡时整树渲染（卡面/卡背/卡组背/连锁）不抛异常', (tester) async {
    final game = DuelFieldGame();
    await tester.pumpWidget(
      SizedBox.fromSize(
        size: const Size(800, 450),
        child: GameWidget(game: game),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    game.applySnapshot(
      FlameFieldSnapshot(
        fieldCards: {
          // 表侧怪兽（ATK/DEF + 连锁角标）。
          '0_4_0': FieldCard(
            code: 1001,
            controller: 0,
            zone: CARD_ZONE_MZONE,
            sequence: 0,
            position: POS_FACEUP_ATTACK,
            attack: 1500,
            defense: 1200,
          ),
          // 里侧守备（卡背 + 横置）。
          '0_4_1': FieldCard(
            code: 1002,
            controller: 0,
            zone: CARD_ZONE_MZONE,
            sequence: 1,
            position: POS_FACEDOWN | POS_DEFENSE,
          ),
        },
        myController: 0,
        phase: DuelPhase.idle,
        inDamageStep: false,
        battlePresentation: null,
        selfDeckShuffleTick: 0,
        oppDeckShuffleTick: 0,
        selfExtraShuffleTick: 0,
        oppExtraShuffleTick: 0,
        summonEffectTick: 0,
        summonEffectEvent: null,
        // 卡组 3 张 → 卡组顶卡走「卡组背」样式。
        selfDeck: 3,
        oppDeck: 0,
        zoneCodes: const {},
        inlineSelectedFieldKeys: const {'0_4_0'},
        inlineSelectableFieldKeys: const {},
        placeTargetFieldKeys: const {},
        activatableZoneKeys: const {},
        chainOrderBySlotKey: const {'0_4_0': 1},
        selfHand: const HandSnapshot.empty(),
        oppHand: const HandSnapshot.empty(),
      ),
    );

    // 场上卡层已接管全部卡槽与卡体：每个槽位挂一个 CardComponent。
    final fieldCards = game.fieldCards;
    expect(fieldCards, isNotNull);
    expect(fieldCards!.slots, hasLength(32));
    expect(
      fieldCards.slots.every((slot) => slot.cardComponent != null),
      isTrue,
    );
    expect(
      fieldCards.slots.any(
        (slot) =>
            slot.cardComponent?.code == 1001 && !slot.cardComponent!.faceDown,
      ),
      isTrue,
    );
    // UI 状态由场上卡层决定：选中高亮与连锁序号都写给对应卡槽/卡体。
    expect(fieldCards.highlightOf('0_4_0'), CardSlotHighlight.checked);
    expect(fieldCards.at('0_4_0')?.chainSequence, 1);
    // 卡组顶卡：卡组背 + 右下角数量。
    final deckTop = fieldCards.at('self_deck');
    expect(deckTop, isNotNull);
    expect(deckTop!.deckTop, isTrue);
    expect(deckTop.count, 3);

    // 多帧推进：卡图加载回调、连锁徽标计时与绘制路径都要跑过。
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('场上卡主点击由 CardComponent.onTap 派发（仅一次）', (tester) async {
    final selectedCodes = <int?>[];
    final game = DuelFieldGame(
      onCardSelect: (_, code) => selectedCodes.add(code),
    );
    await tester.pumpWidget(
      SizedBox.fromSize(
        size: const Size(800, 450),
        child: GameWidget(game: game),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    game.applySnapshot(
      FlameFieldSnapshot(
        fieldCards: {
          '0_4_0': FieldCard(
            code: 1001,
            controller: 0,
            zone: CARD_ZONE_MZONE,
            sequence: 0,
            position: POS_FACEUP_ATTACK,
            attack: 1500,
            defense: 1200,
          ),
        },
        myController: 0,
        phase: DuelPhase.idle,
        inDamageStep: false,
        battlePresentation: null,
        selfDeckShuffleTick: 0,
        oppDeckShuffleTick: 0,
        selfExtraShuffleTick: 0,
        oppExtraShuffleTick: 0,
        summonEffectTick: 0,
        summonEffectEvent: null,
        selfDeck: 0,
        oppDeck: 0,
        zoneCodes: const {},
        inlineSelectedFieldKeys: const {},
        inlineSelectableFieldKeys: const {},
        placeTargetFieldKeys: const {},
        activatableZoneKeys: const {},
        chainOrderBySlotKey: const {},
        selfHand: const HandSnapshot.empty(),
        oppHand: const HandSnapshot.empty(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final card = game.fieldCards!.at('0_4_0')!;
    var cardTaps = 0;
    final slotAction = card.onTap!;
    card.onTap = () {
      cardTaps++;
      slotAction();
    };

    final center = game.worldToWidget(
      Vector2(DuelFieldLayout.colX[1], DuelFieldLayout.monsterY),
    );
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));

    expect(cardTaps, 1, reason: '主点击应由卡体自己接收');
    expect(selectedCodes, [1001], reason: '槽位动作只派发一次');
  });

  testWidgets('场上卡 hover 驱动槽位缩放，移出后复位', (tester) async {
    final game = DuelFieldGame();
    await tester.pumpWidget(
      SizedBox.fromSize(
        size: const Size(800, 450),
        child: GameWidget(game: game),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.applySnapshot(
      FlameFieldSnapshot(
        fieldCards: {
          '0_4_0': FieldCard(
            code: 1001,
            controller: 0,
            zone: CARD_ZONE_MZONE,
            sequence: 0,
            position: POS_FACEUP_ATTACK,
            attack: 1500,
            defense: 1200,
          ),
        },
        myController: 0,
        phase: DuelPhase.idle,
        inDamageStep: false,
        battlePresentation: null,
        selfDeckShuffleTick: 0,
        oppDeckShuffleTick: 0,
        selfExtraShuffleTick: 0,
        oppExtraShuffleTick: 0,
        summonEffectTick: 0,
        summonEffectEvent: null,
        selfDeck: 0,
        oppDeck: 0,
        zoneCodes: const {},
        inlineSelectedFieldKeys: const {},
        inlineSelectableFieldKeys: const {},
        placeTargetFieldKeys: const {},
        activatableZoneKeys: const {},
        chainOrderBySlotKey: const {},
        selfHand: const HandSnapshot.empty(),
        oppHand: const HandSnapshot.empty(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final card = game.fieldCards!.at('0_4_0')!;
    final slot = card.parent! as CardSlotComponent;
    final center = game.worldToWidget(
      Vector2(DuelFieldLayout.colX[1], DuelFieldLayout.monsterY),
    );
    final pointer = TestPointer(1, PointerDeviceKind.mouse);

    await tester.sendEventToBinding(pointer.hover(center));
    await tester.pump(const Duration(milliseconds: 350));
    expect(slot.scale.x, greaterThan(1.0), reason: 'hover 应放大槽位');

    await tester.sendEventToBinding(pointer.hover(const Offset(10, 10)));
    await tester.pump(const Duration(milliseconds: 350));
    expect(slot.scale.x, closeTo(1.0, 0.01), reason: '移出后应复位');
  });

  testWidgets('场上卡右键由 CardComponent 派发', (tester) async {
    final secondary = <int?>[];
    final game = DuelFieldGame(
      contextMenuEnabled: true,
      onFieldCardSecondaryTap: (_, code) => secondary.add(code),
    );
    await tester.pumpWidget(
      SizedBox.fromSize(
        size: const Size(800, 450),
        child: GameWidget(game: game),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.applySnapshot(
      FlameFieldSnapshot(
        fieldCards: {
          '0_4_0': FieldCard(
            code: 1001,
            controller: 0,
            zone: CARD_ZONE_MZONE,
            sequence: 0,
            position: POS_FACEUP_ATTACK,
            attack: 1500,
            defense: 1200,
          ),
        },
        myController: 0,
        phase: DuelPhase.idle,
        inDamageStep: false,
        battlePresentation: null,
        selfDeckShuffleTick: 0,
        oppDeckShuffleTick: 0,
        selfExtraShuffleTick: 0,
        oppExtraShuffleTick: 0,
        summonEffectTick: 0,
        summonEffectEvent: null,
        selfDeck: 0,
        oppDeck: 0,
        zoneCodes: const {},
        inlineSelectedFieldKeys: const {},
        inlineSelectableFieldKeys: const {},
        placeTargetFieldKeys: const {},
        activatableZoneKeys: const {},
        chainOrderBySlotKey: const {},
        selfHand: const HandSnapshot.empty(),
        oppHand: const HandSnapshot.empty(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final center = game.worldToWidget(
      Vector2(DuelFieldLayout.colX[1], DuelFieldLayout.monsterY),
    );
    final pointer = TestPointer(
      1,
      PointerDeviceKind.mouse,
      1,
      kSecondaryMouseButton,
    );
    await tester.sendEventToBinding(pointer.down(center));
    await tester.pump();
    await tester.sendEventToBinding(pointer.up());
    await tester.pump();

    expect(secondary, [1001]);
  });

  group('场上卡 → CardComponent 转译', () {
    FieldCard fieldCard({
      int zone = CARD_ZONE_MZONE,
      int position = POS_FACEUP_ATTACK,
      int? attack,
      int? defense,
    }) => FieldCard(
      code: 1001,
      controller: 0,
      zone: zone,
      sequence: 0,
      position: position,
      attack: attack,
      defense: defense,
    );

    CardComponent newCard() => CardComponent(
      width: CardSlotComponent.cardWidth,
      height: CardSlotComponent.cardHeight,
    );

    test('表侧攻击：卡号/里侧/横置状态写入卡体', () {
      final card = newCard();
      ZoneGridComponent.applyFieldCardToCard(
        card,
        fieldCard(attack: 1500, defense: 1200),
        isMonster: true,
      );

      expect(card.bodyVisible, isTrue);
      expect(card.code, 1001);
      expect(card.faceDown, isFalse);
      expect(card.rotated, isFalse);
    });

    test('守备表示只横置怪兽区；里侧守备保持横置', () {
      final monster = newCard();
      ZoneGridComponent.applyFieldCardToCard(
        monster,
        fieldCard(position: POS_DEFENSE),
        isMonster: true,
      );
      expect(monster.rotated, isTrue);

      // 魔陷区（非怪兽）即使 position 带守备位也保持竖放。
      final spellTrap = newCard();
      ZoneGridComponent.applyFieldCardToCard(
        spellTrap,
        fieldCard(zone: CARD_ZONE_SZONE, position: POS_DEFENSE),
        isMonster: false,
      );
      expect(spellTrap.rotated, isFalse);

      final facedown = newCard();
      ZoneGridComponent.applyFieldCardToCard(
        facedown,
        fieldCard(position: POS_FACEDOWN | POS_DEFENSE),
        isMonster: true,
      );
      expect(facedown.faceDown, isTrue);
      expect(facedown.rotated, isTrue);
    });

    test('卡组槽位使用卡组背', () {
      final card = newCard();
      ZoneGridComponent.applyFieldCardToCard(
        card,
        fieldCard(zone: CARD_ZONE_DECK, position: POS_FACEDOWN),
        isMonster: false,
      );
      expect(card.deckTop, isTrue);
      expect(card.faceDown, isTrue);
    });

    test('卡槽 attachCard 只负责挂载与摆位', () {
      final slot = CardSlotComponent(label: 'M 1');
      final card = newCard();
      slot.attachCard(card);

      expect(slot.cardComponent, same(card));
      expect(
        card.position.x,
        closeTo(
          (DuelFieldLayout.slotHitWidth - CardSlotComponent.cardWidth) / 2,
          1e-6,
        ),
      );
      expect(
        card.position.y,
        closeTo(
          (DuelFieldLayout.slotHitHeight - CardSlotComponent.cardHeight) / 2,
          1e-6,
        ),
      );
    });
  });
}
