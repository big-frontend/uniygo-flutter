import 'package:duelink/duelink.dart';

/// 房间的七个平级页面，顺序必须与 TabBarView 一致。
enum DuelRoomTab {
  lobby,
  hand,
  turn,
  loading,
  field,
  end,
  sideDecking,
}

DuelRoomTab duelRoomTabFor({
  required RoomStage stage,
  required bool showResult,
  required bool fieldReady,
}) {
  if (showResult) return DuelRoomTab.end;
  if (stage is RoomSideDecking) return DuelRoomTab.sideDecking;
  if (stage is RoomSelectingHand || stage is RoomHandResult) {
    return DuelRoomTab.hand;
  }
  if (stage is RoomSelectingTurn) return DuelRoomTab.turn;
  if (stage is RoomStartDuel) return DuelRoomTab.loading;
  if (stage is RoomInDuel) {
    return fieldReady ? DuelRoomTab.field : DuelRoomTab.loading;
  }
  return DuelRoomTab.lobby;
}
