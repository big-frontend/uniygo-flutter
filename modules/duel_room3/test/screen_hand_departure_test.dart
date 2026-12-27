import 'package:biz/ygo_data_service.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/service_providers.dart';
import 'package:duelink/duelink.dart' show IDuelService, RoomInDuel;
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/util/chain_departure_stage.dart';
import 'package:duel_room3/field/field_interaction.dart';
import 'package:duel_room3/widgets/duel_backdrop.dart';
import 'package:duel_room3/field/widgets/card/card_widget.dart';
import 'package:duel_room3/field/widgets/screen_hands.dart';
import 'package:duelink/duelink.dart' show CARD_ZONE_GRAVE, CARD_ZONE_HAND;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Room extends DuelRoomNotifier {
  @override
  DuelRoomState build() =>
      const DuelRoomState(stage: RoomInDuel(isFirstTurn: true));
}

class _Data extends Fake implements YgoDataService {}

class _Duel extends Fake implements IDuelService {}

void main() {
  testWidgets('R3 横屏完整使用窗口，保留键盘高度', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(
          size: Size(844, 390),
          padding: EdgeInsets.only(left: 44, bottom: 21),
          viewPadding: EdgeInsets.only(left: 44, bottom: 21),
          viewInsets: EdgeInsets.only(bottom: 160),
        ),
        child: DuelViewport(child: SizedBox.expand(key: ValueKey('viewport'))),
      ),
    );
    final target = find.byKey(const ValueKey('viewport'));
    expect(tester.getRect(target), Offset.zero & const Size(844, 390));
    final media = MediaQuery.of(tester.element(target));
    expect(media.padding, EdgeInsets.zero);
    expect(media.viewInsets.bottom, 160);
  });

  for (final size in const [
    Size(844, 390),
    Size(1180, 820),
    Size(1800, 969),
    Size(1920, 1080),
  ]) {
    test('对方手牌缩小居中，从右向左发牌 $size', () {
      for (final count in [1, 5, 18]) {
        var previous = size.width;
        for (var i = 0; i < count; i++) {
          final own = ScreenHands.cardRect(size, count, i, raised: false);
          final opp = ScreenHands.opponentCardRect(size, count, i);
          final opposite = ScreenHands.opponentCardRect(
            size,
            count,
            count - 1 - i,
          );
          expect(opp.height / own.height, inInclusiveRange(.6399, .7201));
          expect(opp.width / opp.height, closeTo(59 / 86, .001));
          expect(opp.center.dx + opposite.center.dx, closeTo(size.width, .001));
          expect(opp.bottom, lessThan(size.height * .105));
          expect(opp.center.dx, lessThan(previous));
          previous = opp.center.dx;
        }
      }
    });
  }

  testWidgets('对方手牌停留展示无效，补位卡不继承连锁序号或无效标记', (tester) async {
    final stage = ChainDepartureStage();
    const before = DuelBoardState(opponentHand: [0, 0]);
    const chain = DuelChainState(
      chainSealed: true,
      chains: [
        ChainLink(
          controller: 1,
          zone: CARD_ZONE_HAND,
          sequence: 0,
          code: 10,
          disabled: true,
        ),
      ],
    );
    stage.update(board: before, chain: chain);
    final after = before.copyWith(
      opponentHand: [0],
      oppGrave: 1,
      opponentGraveCodes: [10],
      cardMoveTick: 1,
      cardMoveEvent: const CardMoveEvent(
        id: 1,
        code: 10,
        fromController: 1,
        fromLocation: CARD_ZONE_HAND,
        fromSequence: 0,
        toController: 1,
        toLocation: CARD_ZONE_GRAVE,
        toSequence: 0,
      ),
    );
    stage.update(board: after, chain: chain);
    Future<void> render() => tester.pumpWidget(
      ProviderScope(
        overrides: [
          dataServiceProvider.overrideWithValue(_Data()),
          duelRoomProvider.overrideWith(_Room.new),
          duelServiceProvider.overrideWithValue(_Duel()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (_, ref, _) =>
                  ScreenHands(input: FieldInteraction(ref), stage: stage),
            ),
          ),
        ),
      ),
    );
    await render();
    expect(find.byType(CardBackface), findsNWidgets(2));
    expect(find.text('效果无效'), findsOneWidget);
    expect(
      tester.widget<CardWidget>(find.byType(CardWidget).first).chainSequence,
      1,
    );
    stage.tick(.02);
    await render();
    expect(find.byType(CardBackface), findsOneWidget);
    expect(find.text('效果无效'), findsNothing);
    expect(
      tester.widget<CardWidget>(find.byType(CardWidget)).chainSequence,
      isNull,
    );
  });
}
