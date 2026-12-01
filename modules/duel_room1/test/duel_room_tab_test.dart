import 'package:duel_room1/tab.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seven tabs keep the requested flow order', () {
    expect(DuelRoomTab.values, const [
      DuelRoomTab.lobby,
      DuelRoomTab.hand,
      DuelRoomTab.turn,
      DuelRoomTab.loading,
      DuelRoomTab.field,
      DuelRoomTab.end,
      DuelRoomTab.sideDecking,
    ]);
  });

  test('room stages resolve to their independent tabs', () {
    expect(
      duelRoomTabFor(
        stage: const RoomSelectingHand(),
        showResult: false,
        fieldReady: false,
      ),
      DuelRoomTab.hand,
    );
    expect(
      duelRoomTabFor(
        stage: const RoomSelectingTurn(),
        showResult: false,
        fieldReady: false,
      ),
      DuelRoomTab.turn,
    );
    expect(
      duelRoomTabFor(
        stage: const RoomStartDuel(),
        showResult: false,
        fieldReady: false,
      ),
      DuelRoomTab.loading,
    );
    expect(
      duelRoomTabFor(
        stage: const RoomInDuel(isFirstTurn: true),
        showResult: false,
        fieldReady: false,
      ),
      DuelRoomTab.loading,
    );
    expect(
      duelRoomTabFor(
        stage: const RoomInDuel(isFirstTurn: true),
        showResult: false,
        fieldReady: true,
      ),
      DuelRoomTab.field,
    );
    expect(
      duelRoomTabFor(
        stage: const RoomSideDecking(),
        showResult: false,
        fieldReady: true,
      ),
      DuelRoomTab.sideDecking,
    );
  });

  test('effective result has priority over side-decking', () {
    expect(
      duelRoomTabFor(
        stage: const RoomSideDecking(),
        showResult: true,
        fieldReady: true,
      ),
      DuelRoomTab.end,
    );
  });
}
