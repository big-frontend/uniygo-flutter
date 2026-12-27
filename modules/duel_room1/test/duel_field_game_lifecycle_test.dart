import 'package:biz/duel/states/playmat_anchor_data.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/util/chain_departure_stage.dart';
import 'package:duelink/duelink.dart' show CARD_ZONE_SZONE, CARD_ZONE_GRAVE;
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _PreviewGame extends DuelFieldGame with DuelFieldPreviewMixin {
  _PreviewGame() : super(listenProviders: false);
}

void main() {
  testWidgets('无效标记在飞牌发出前从实际场上组件移除，静止卡到期也会刷新', (tester) async {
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
    const board = DuelBoardState(
      fieldCards: {
        '0_8_0': FieldCard(
          code: 10,
          controller: 0,
          zone: CARD_ZONE_SZONE,
          sequence: 0,
        ),
        '0_8_1': FieldCard(
          code: 20,
          controller: 0,
          zone: CARD_ZONE_SZONE,
          sequence: 1,
        ),
      },
    );
    const link = ChainLink(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    game.applyPreviewState(board: board);
    game.chainState = const DuelChainState(chains: [link]);
    game.applyPreviewState();
    const move = CardMoveEvent(
      id: 1,
      code: 10,
      fromController: 0,
      fromLocation: CARD_ZONE_SZONE,
      fromSequence: 0,
      toController: 0,
      toLocation: CARD_ZONE_GRAVE,
      toSequence: 0,
    );
    final moved = board.copyWith(
      fieldCards: {'0_8_1': board.fieldCards['0_8_1']!},
      cardMoveTick: 1,
      cardMoveEvent: move,
      selfGrave: 1,
      selfGraveCodes: [10],
    );
    game.applyPreviewState(board: moved);
    game.chainState = DuelChainState(
      chains: [
        link.copyWith(negated: true),
        const ChainLink(
          code: 20,
          controller: 0,
          zone: CARD_ZONE_SZONE,
          sequence: 1,
          disabled: true,
        ),
      ],
    );
    game.applyPreviewState();
    expect(
      game.fieldCardsComponent.at('0_8_0')!.chainFailure,
      ChainFailure.negated,
    );
    expect(
      game.fieldCardsComponent.at('0_8_1')!.chainFailure,
      ChainFailure.disabled,
    );
    game.update(0.02);
    expect(game.moveFlights, hasLength(1));
    expect(game.fieldCardsComponent.at('0_8_0')!.chainFailure, isNull);
    expect(game.fieldCardsComponent.at('0_8_0')!.chainSequence, isNull);
    expect(game.fieldCardsComponent.at('0_8_1')!.chainSequence, 2);
    expect(
      game.fieldCardsComponent.at('0_8_1')!.chainFailure,
      ChainFailure.disabled,
    );
    game.update(ChainDepartureStage.failureHoldSeconds);
    expect(game.fieldCardsComponent.at('0_8_1')!.chainFailure, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('首帧前设置手牌栏可见性并在装配时上报锚点，不触发 LateInitializationError', (
    tester,
  ) async {
    final game = DuelFieldGame(listenProviders: false);
    game.setHandBarsVisible(true);
    PlaymatAnchorData? reported;
    game.onAnchorsChanged = (data) => reported = data;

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

    expect(tester.takeException(), isNull);
    expect(game.handBarsVisible, isTrue);
    expect(reported, isNotNull);
  });
}
