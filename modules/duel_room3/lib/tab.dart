import 'package:duelink/duelink.dart';

/// 一次只挂载一个阶段。跨局时旧 result 可能晚于新 stage 清空。
enum DuelRoomTab {
  lobby,
  hand,
  turn,
  loading,
  field,
  sideDecking,
  end;

  static DuelRoomTab resolve(
    RoomStage stage, {
    required bool hasResult,
    required bool introDone,
    required bool editingSide,
  }) => switch (stage) {
    RoomSelectingHand() || RoomHandResult() => hand,
    RoomSelectingTurn() => turn,
    RoomStartDuel() => lobby,
    RoomInDuel() => introDone ? field : loading,
    RoomDuelEnded() => end,
    RoomSideDecking() => editingSide ? sideDecking : end,
    _ => hasResult ? end : lobby,
  };
}
