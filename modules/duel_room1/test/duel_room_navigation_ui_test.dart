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
