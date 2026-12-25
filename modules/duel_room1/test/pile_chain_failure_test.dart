import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:duelink/duelink.dart'
    show CARD_ZONE_GRAVE, CARD_ZONE_REMOVED, PlayerType;
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Board extends DuelBoardNotifier {
  @override
  DuelBoardState build() => const DuelBoardState(
    mySeat: 0,
    myController: 0,
    selfHand: [111],
    cardMoveTick: 1,
    selfGrave: 1,
    selfGraveCodes: [12345],
    oppGrave: 1,
    opponentGraveCodes: [22222],
    selfRemoved: 1,
    selfRemovedCodes: [67890],
    oppRemoved: 1,
    opponentRemovedCodes: [33333],
  );
}

class _Chain extends DuelChainNotifier {
  @override
  DuelChainState build() => const DuelChainState();

  void push(ChainLink link) {
    state = state.copyWith(chains: [...state.chains, link]);
  }
}

class _Select extends SelectNotifier {
  @override
  SelectState build() => const SelectState();
}

class _Room extends DuelRoomNotifier {
  @override
  DuelRoomState build() => const DuelRoomState(selfType: PlayerType.player1);
}

class _PreviewGame extends DuelFieldGame with DuelFieldPreviewMixin {
  _PreviewGame() : super(listenProviders: false);
}

void main() {
  testWidgets('真实链路：墓地/除外发动被无效或效果被无效时写入 BAN 标记', (tester) async {
    final chain = _Chain();
    final game = DuelFieldGame();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          duelRoomProvider.overrideWith(_Room.new),
          duelBoardProvider.overrideWith(_Board.new),
          duelChainProvider.overrideWith(() => chain),
          selectProvider.overrideWith(_Select.new),
        ],
        child: RiverpodAwareGameWidget<DuelFieldGame>(
          key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
          game: game,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    // 己方墓地发动 → 发动被无效；对方除外发动 → 效果被无效。
    chain.push(
      const ChainLink(
        code: 12345,
        controller: 0,
        zone: CARD_ZONE_GRAVE,
        sequence: 0,
      ),
    );
    chain.push(
      const ChainLink(
        code: 33333,
        controller: 1,
        zone: CARD_ZONE_REMOVED,
        sequence: 0,
      ),
    );
    await tester.pump();
    expect(game.chainFailureBySlotKey, isEmpty);

    chain.negateChain(0);
    chain.negateChain(1, disabled: true);
    await tester.pump();
    expect(
      game.chainFailureBySlotKey['self_grave'],
      ChainFailure.negated,
      reason: '墓地环的失败标记应进入场卡失败映射',
    );
    expect(game.chainFailureBySlotKey['opp_removed'], ChainFailure.disabled);
    expect(
      game.fieldCardsComponent.at('self_grave')!.chainFailure,
      ChainFailure.negated,
    );
    expect(
      game.fieldCardsComponent.at('opp_removed')!.chainFailure,
      ChainFailure.disabled,
    );

    // 连锁结束清栈后 BAN 仍停留一段时间。
    chain.handleChainEnd(null);
    await tester.pump();
    expect(
      game.fieldCardsComponent.at('self_grave')!.chainFailure,
      ChainFailure.negated,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('预览：己方/对方墓地与除外堆均能写入 BAN 标记', (tester) async {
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
      myController: 0,
      selfGrave: 1,
      selfGraveCodes: [12345],
      oppGrave: 1,
      opponentGraveCodes: [22222],
      selfRemoved: 1,
      selfRemovedCodes: [67890],
      oppRemoved: 1,
      opponentRemovedCodes: [33333],
    );
    game.applyPreviewState(board: board);
    game.chainState = const DuelChainState(
      chains: [
        ChainLink(
          code: 12345,
          controller: 0,
          zone: CARD_ZONE_GRAVE,
          sequence: 0,
          negated: true,
        ),
        ChainLink(
          code: 22222,
          controller: 1,
          zone: CARD_ZONE_GRAVE,
          sequence: 0,
          disabled: true,
        ),
        ChainLink(
          code: 67890,
          controller: 0,
          zone: CARD_ZONE_REMOVED,
          sequence: 0,
          negated: true,
        ),
        ChainLink(
          code: 33333,
          controller: 1,
          zone: CARD_ZONE_REMOVED,
          sequence: 0,
          disabled: true,
        ),
      ],
    );
    game.applyPreviewState();
    expect(
      game.fieldCardsComponent.at('self_grave')!.chainFailure,
      ChainFailure.negated,
    );
    expect(
      game.fieldCardsComponent.at('opp_grave')!.chainFailure,
      ChainFailure.disabled,
    );
    expect(
      game.fieldCardsComponent.at('self_removed')!.chainFailure,
      ChainFailure.negated,
    );
    expect(
      game.fieldCardsComponent.at('opp_removed')!.chainFailure,
      ChainFailure.disabled,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
