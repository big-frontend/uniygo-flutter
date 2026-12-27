import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/util/chain_departure_stage.dart';
import 'package:duel_room1/field/components/card/card_component.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/field/vfx/card_destroy_feedback.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_FZONE,
        CARD_ZONE_GRAVE,
        CARD_ZONE_HAND,
        CARD_ZONE_MZONE,
        CARD_ZONE_SZONE,
        CardDestroyKind,
        MoveReason;
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _PreviewGame extends DuelFieldGame with DuelFieldPreviewMixin {
  _PreviewGame() : super(listenProviders: false);
}

CardMoveEvent _move({
  int id = 1,
  int code = 10,
  int fromController = 0,
  int fromLocation = CARD_ZONE_MZONE,
  int fromSequence = 0,
  int toController = 0,
  int toLocation = CARD_ZONE_GRAVE,
  int toSequence = 0,
  int reason = 0,
}) => CardMoveEvent(
  id: id,
  code: code,
  fromController: fromController,
  fromLocation: fromLocation,
  fromSequence: fromSequence,
  toController: toController,
  toLocation: toLocation,
  toSequence: toSequence,
  reason: reason,
);

Future<_PreviewGame> _pumpGame(WidgetTester tester) async {
  final game = _PreviewGame();
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: RiverpodAwareGameWidget<DuelFieldGame>(
          key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
          game: game,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return game;
}

Future<void> _disposeGame(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

void main() {
  group('cardDestroyFeedbackFor', () {
    test('普通移动不触发破坏反馈', () {
      // 普通送墓 / 回手 / 额外卡组 / 解放。
      expect(cardDestroyFeedbackFor(_move()), isNull);
      expect(
        cardDestroyFeedbackFor(
          _move(
            reason: MoveReason.returned.value,
            toLocation: CARD_ZONE_HAND,
          ),
        ),
        isNull,
      );
      expect(
        cardDestroyFeedbackFor(_move(reason: MoveReason.release.value)),
        isNull,
      );
      expect(
        cardDestroyFeedbackFor(_move(reason: MoveReason.effect.value)),
        isNull,
      );
      // 不区分来源区域：手牌/墓地发动的卡被破坏同样触发破坏反馈。
      expect(
        cardDestroyFeedbackFor(
          _move(
            fromLocation: CARD_ZONE_HAND,
            reason: MoveReason.destroy | MoveReason.effect,
          ),
        )?.kind,
        CardDestroyKind.effect,
      );
      expect(
        cardDestroyFeedbackFor(
          _move(
            fromLocation: CARD_ZONE_GRAVE,
            reason: MoveReason.destroy | MoveReason.battle,
          ),
        )?.kind,
        CardDestroyKind.battle,
      );
    });

    test('场上破坏按类型映射，效果与战斗破坏颜色/强度可区分', () {
      final effect = cardDestroyFeedbackFor(
        _move(reason: MoveReason.destroy | MoveReason.effect),
      )!;
      final battle = cardDestroyFeedbackFor(
        _move(reason: MoveReason.destroy | MoveReason.battle),
      )!;
      expect(effect.kind, CardDestroyKind.effect);
      expect(battle.kind, CardDestroyKind.battle);
      expect(effect.color, isNot(battle.color));
      expect(battle.flashAlpha, greaterThan(effect.flashAlpha));
      expect(battle.flashDuration, greaterThan(effect.flashDuration));
      expect(
        battle.slotFlashDuration,
        greaterThanOrEqualTo(effect.slotFlashDuration),
      );
      expect(effect.burst, isTrue);
      expect(battle.burst, isTrue);

      // 融合区（FZONE）来源也属于场上破坏。
      expect(
        cardDestroyFeedbackFor(
          _move(
            fromLocation: CARD_ZONE_FZONE,
            reason: MoveReason.destroy | MoveReason.effect,
          ),
        )?.kind,
        CardDestroyKind.effect,
      );
      // 代价破坏 / 其它破坏（无 battle/effect 位）也能区分。
      expect(
        cardDestroyFeedbackFor(
          _move(reason: MoveReason.destroy | MoveReason.cost),
        )?.kind,
        CardDestroyKind.cost,
      );
      expect(
        cardDestroyFeedbackFor(_move(reason: MoveReason.destroy.value))?.kind,
        CardDestroyKind.other,
      );
    });
  });

  testWidgets('普通场上移动：飞牌照常播放，不触发破坏反馈', (tester) async {
    final game = await _pumpGame(tester);
    const card = FieldCard(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_MZONE,
      sequence: 0,
    );
    const board = DuelBoardState(fieldCards: {'0_4_0': card});
    game.applyPreviewState(board: board);
    game.applyPreviewState(
      board: board.copyWith(
        fieldCards: const {},
        selfGrave: 1,
        selfGraveCodes: const [10],
        cardMoveTick: 1,
        cardMoveEvent: _move(),
      ),
    );
    expect(game.moveFlights, hasLength(1));
    expect(game.fieldFeedbackComponent.pulseCount, 0);
    expect(game.fieldRelationOverlay.slotPulseCount, 0);
    await _disposeGame(tester);
  });

  testWidgets('场上卡被效果破坏：实际离场时触发一次破坏反馈', (tester) async {
    final game = await _pumpGame(tester);
    const card = FieldCard(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_MZONE,
      sequence: 0,
    );
    const board = DuelBoardState(fieldCards: {'0_4_0': card});
    game.applyPreviewState(board: board);
    final moved = board.copyWith(
      fieldCards: const {},
      selfGrave: 1,
      selfGraveCodes: const [10],
      cardMoveTick: 1,
      cardMoveEvent: _move(
        reason: MoveReason.destroy | MoveReason.effect,
      ),
    );
    game.applyPreviewState(board: moved);
    expect(game.moveFlights, hasLength(1));
    final flying = game.moveFlights.single
        .children
        .whereType<CardComponent>()
        .single;
    expect(flying.chainDestroyed, isTrue, reason: '效果破坏离场显示裂纹破坏样式');
    expect(game.fieldFeedbackComponent.pulseCount, 1);
    expect(game.fieldRelationOverlay.slotPulseCount, 1);

    // 同一事件重复提交 / 推进一帧都不会重复触发。
    game.applyPreviewState(board: moved);
    game.update(0.01);
    expect(game.fieldFeedbackComponent.pulseCount, 1);
    expect(game.fieldRelationOverlay.slotPulseCount, 1);
    await _disposeGame(tester);
  });

  testWidgets('战斗破坏：已有战斗动效，飞行途中不叠加裂纹破坏样式', (tester) async {
    final game = await _pumpGame(tester);
    const card = FieldCard(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_MZONE,
      sequence: 0,
    );
    const board = DuelBoardState(fieldCards: {'0_4_0': card});
    game.applyPreviewState(board: board);
    game.applyPreviewState(
      board: board.copyWith(
        fieldCards: const {},
        selfGrave: 1,
        selfGraveCodes: const [10],
        cardMoveTick: 1,
        cardMoveEvent: _move(
          reason: MoveReason.destroy | MoveReason.battle,
        ),
      ),
    );
    expect(game.moveFlights, hasLength(1));
    final flying = game.moveFlights.single
        .children
        .whereType<CardComponent>()
        .single;
    expect(flying.chainDestroyed, isFalse);
    expect(flying.chainFailure, isNull);
    expect(game.fieldFeedbackComponent.pulseCount, 1);
    await _disposeGame(tester);
  });

  testWidgets('手牌发动卡效果被无效后破坏：带着手牌 BAN 起飞，不再叠加破坏反馈', (tester) async {
    final game = await _pumpGame(tester);
    const code = 24224830;
    const board0 = DuelBoardState(selfHand: [5, code]);
    const link = ChainLink(
      code: code,
      controller: 0,
      zone: CARD_ZONE_HAND,
      sequence: 1,
    );
    game.applyPreviewState(board: board0);
    game.applyPreviewState(
      board: board0,
      chain: DuelChainState(chains: [link.copyWith(disabled: true)]),
    );
    expect(
      game.handFanSelfComponent.cardOf(1)?.chainFailure,
      ChainFailure.disabled,
      reason: '手牌发动的卡被无效时，手牌卡面也要显示 BAN 覆盖层',
    );

    final moved = board0.copyWith(
      selfHand: const [5],
      selfGrave: 1,
      selfGraveCodes: const [code],
      cardMoveTick: 1,
      cardMoveEvent: _move(
        code: code,
        fromLocation: CARD_ZONE_HAND,
        fromSequence: 1,
        reason: MoveReason.destroy | MoveReason.effect,
      ),
    );
    game.applyPreviewState(
      board: moved,
      chain: DuelChainState(chains: [link.copyWith(disabled: true)]),
    );
    expect(game.displayBoardState.selfHand, [5, code]);
    expect(game.handFanSelfComponent.cardOf(1)?.chainFailure, isNotNull);
    expect(game.fieldFeedbackComponent.pulseCount, 0);
    expect(game.moveFlights, isEmpty);

    // 失败已确定：下一帧直接带着 BAN 起飞，不再原地停留 0.9s，也不播破坏爆发。
    game.update(0.02);
    expect(game.displayBoardState.selfHand, [5]);
    expect(game.handFanSelfComponent.cardOf(1), isNull);
    expect(
      game.fieldFeedbackComponent.pulseCount,
      0,
      reason: '已有 BAN 提醒，不再播破坏爆发',
    );
    expect(game.moveFlights, isNotEmpty);
    final flight = game.moveFlights.single;
    final flying = flight.children.whereType<CardComponent>().single;
    expect(
      flying.chainFailure,
      ChainFailure.disabled,
      reason: '飞行途中继续显示 BAN 覆盖层',
    );
    expect(
      flying.chainSequence,
      1,
      reason: '飞行途中继续显示连锁序号',
    );
    expect(
      flying.chainDestroyed,
      isTrue,
      reason: '因破坏离场时覆盖层改用裂纹破坏样式',
    );
    await _disposeGame(tester);
  });

  testWidgets('连锁暂存的场上破坏：压住期间不触发，放行补播时只触发一次', (tester) async {
    final game = await _pumpGame(tester);
    const card = FieldCard(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    const board0 = DuelBoardState(fieldCards: {'0_8_0': card});
    const link = ChainLink(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    game.applyPreviewState(board: board0);
    game.applyPreviewState(
      board: board0,
      chain: const DuelChainState(chains: [link]),
    );

    final moved = board0.copyWith(
      fieldCards: const {},
      selfGrave: 1,
      selfGraveCodes: const [10],
      cardMoveTick: 1,
      cardMoveEvent: _move(
        fromLocation: CARD_ZONE_SZONE,
        reason: MoveReason.destroy | MoveReason.effect,
      ),
    );
    game.applyPreviewState(
      board: moved,
      chain: const DuelChainState(chains: [link]),
    );
    // 连锁组建期：离场被暂存，卡还在展示场地上，不播飞牌也不触发破坏反馈。
    expect(game.displayBoardState.fieldCards.containsKey('0_8_0'), isTrue);
    expect(game.moveFlights, isEmpty);
    expect(game.fieldFeedbackComponent.pulseCount, 0);
    expect(game.fieldRelationOverlay.slotPulseCount, 0);

    // 该环结算成功：下一帧直接带着连锁序号起飞并补播破坏反馈。
    game.applyPreviewState(
      board: moved,
      chain: DuelChainState(
        chains: [link.copyWith(solved: true)],
        chainSealed: true,
      ),
    );
    expect(game.fieldFeedbackComponent.pulseCount, 0);
    game.update(0.02);
    expect(game.displayBoardState.fieldCards, isEmpty);
    expect(game.moveFlights, hasLength(1));
    final flying = game.moveFlights.single
        .children
        .whereType<CardComponent>()
        .single;
    expect(flying.chainFailure, isNull);
    expect(flying.chainSequence, 1, reason: '结算成功离场也要带连锁序号');
    expect(
      flying.chainDestroyed,
      isTrue,
      reason: '破坏离场即使没有连锁失败也要显示裂纹破坏样式',
    );
    expect(game.fieldFeedbackComponent.pulseCount, 1);
    expect(game.fieldRelationOverlay.slotPulseCount, 1);

    game.update(0.01);
    expect(game.fieldFeedbackComponent.pulseCount, 1);
    expect(game.fieldRelationOverlay.slotPulseCount, 1);
    await _disposeGame(tester);
  });

  testWidgets('效果被无效后立即被破坏：带着 BAN 起飞，不再叠加破坏反馈', (tester) async {
    final game = await _pumpGame(tester);
    const card = FieldCard(
      code: 24224830,
      controller: 1,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    const board0 = DuelBoardState(
      myController: 0,
      fieldCards: {'1_8_0': card},
    );
    const link = ChainLink(
      code: 24224830,
      controller: 1,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    game.applyPreviewState(board: board0);
    game.applyPreviewState(
      board: board0,
      chain: const DuelChainState(chains: [link], chainSealed: true),
    );

    const disabledLink = ChainLink(
      code: 24224830,
      controller: 1,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
      disabled: true,
    );
    const disabledChain = DuelChainState(
      chains: [disabledLink],
      chainSealed: true,
    );
    game.applyPreviewState(board: board0, chain: disabledChain);
    expect(game.chainFailureBySlotKey['1_8_0'], ChainFailure.disabled);
    expect(
      game.fieldCardsComponent.at('1_8_0')?.chainFailure,
      ChainFailure.disabled,
    );

    final moved = board0.copyWith(
      fieldCards: const {},
      oppGrave: 1,
      opponentGraveCodes: const [24224830],
      cardMoveTick: 1,
      cardMoveEvent: _move(
        code: 24224830,
        fromController: 1,
        fromLocation: CARD_ZONE_SZONE,
        toController: 1,
        toLocation: CARD_ZONE_GRAVE,
        reason: MoveReason.destroy | MoveReason.effect,
      ),
    );
    game.applyPreviewState(board: moved, chain: disabledChain);
    expect(game.displayBoardState.fieldCards.containsKey('1_8_0'), isTrue);
    expect(game.chainFailureBySlotKey['1_8_0'], ChainFailure.disabled);
    expect(game.fieldFeedbackComponent.pulseCount, 0);

    // 失败已确定：下一帧直接带着 BAN 起飞，不再播破坏爆发/闪光。
    game.update(0.02);
    expect(game.displayBoardState.fieldCards, isEmpty);
    expect(game.chainFailureBySlotKey, isEmpty);
    expect(game.fieldFeedbackComponent.pulseCount, 0);
    expect(game.fieldRelationOverlay.slotPulseCount, 0);
    final flight = game.moveFlights.single;
    final flying = flight.children.whereType<CardComponent>().single;
    expect(
      flying.chainFailure,
      ChainFailure.disabled,
      reason: '飞行途中继续显示 BAN 覆盖层，落地随飞牌组件隐藏',
    );
    expect(
      flying.chainSequence,
      1,
      reason: '飞行途中继续显示连锁序号，落地随飞牌组件隐藏',
    );
    expect(
      flying.chainDestroyed,
      isTrue,
      reason: '被无效后因破坏离场：覆盖层改用裂纹破坏样式',
    );
    await _disposeGame(tester);
  });
}
