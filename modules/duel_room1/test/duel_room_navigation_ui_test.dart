import 'package:duel_room1/duel_room_page.dart';
import 'package:duel_room1/duel_room_layout.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only waiting stages show the room back button', () {
    expect(
      shouldShowDuelRoomBackButton(inMatch: false, hasResult: false),
      isTrue,
    );
    expect(
      shouldShowDuelRoomBackButton(inMatch: true, hasResult: false),
      isFalse,
    );
    expect(
      shouldShowDuelRoomBackButton(inMatch: false, hasResult: true),
      isFalse,
    );
    expect(
      shouldShowDuelRoomBackButton(
        inMatch: true,
        hasResult: false,
        isSpectator: true,
      ),
      isTrue,
    );
  });

  test('猜拳开始后隐藏回退按钮，等候室/开局读条/换备仍显示', () {
    expect(backButtonHiddenForStage(const RoomSelectingHand()), isTrue);
    expect(
      backButtonHiddenForStage(
        const RoomHandResult(myHand: 1, opponentHand: 2),
      ),
      isTrue,
    );
    expect(backButtonHiddenForStage(const RoomSelectingTurn()), isTrue);
    expect(
      backButtonHiddenForStage(const RoomInDuel(isFirstTurn: true)),
      isTrue,
    );
    expect(backButtonHiddenForStage(const RoomStartDuel()), isFalse);
    expect(backButtonHiddenForStage(const RoomSideDecking()), isFalse);
    expect(
      backButtonHiddenForStage(
        const RoomInLobby(
          selfType: PlayerType.player1,
          isHost: true,
          options: RoomOptions(),
        ),
      ),
      isFalse,
    );
  });

  test('工具栏：决斗中显示，猜拳/结果/选先后攻隐藏，等候室/读条/换备/结算按条件', () {
    bool tools(RoomStage stage, {bool result = false, bool lobby = false}) =>
        shouldShowDuelRoomTools(
          stage: stage,
          hasResult: result,
          isLobby: lobby,
        );
    expect(tools(const RoomSelectingHand()), isFalse);
    expect(tools(const RoomHandResult(myHand: 1, opponentHand: 2)), isFalse);
    expect(tools(const RoomSelectingTurn()), isFalse);
    expect(tools(const RoomInDuel(isFirstTurn: true)), isTrue);
    expect(tools(const RoomStartDuel()), isTrue);
    expect(tools(const RoomSideDecking()), isTrue);
    expect(tools(const RoomSelectingHand(), result: true), isFalse);
    expect(tools(const RoomInDuel(isFirstTurn: true), result: true), isFalse);
    expect(
      tools(
        const RoomInLobby(
          selfType: PlayerType.player1,
          isHost: true,
          options: RoomOptions(),
        ),
        lobby: true,
      ),
      isFalse,
    );
  });

  testWidgets('room back button uses safe padding and opens exit action', (
    tester,
  ) async {
    var presses = 0;
    final spec = DuelRoomLayoutSpec.fixed;

    await tester.pumpWidget(
      MaterialApp(
        home: DuelRoomLayout(
          spec: spec,
          child: Stack(
            children: [DuelRoomBackButton(onPressed: () => presses++)],
          ),
        ),
      ),
    );

    final button = find.byKey(const ValueKey('duel-room-back-button'));
    expect(tester.getTopLeft(button), const Offset(18, 18));
    expect(tester.getSize(button), const Size.square(44));
    expect(find.byTooltip('退出房间'), findsOneWidget);

    await tester.tap(button);
    expect(presses, 1);
  });
}
