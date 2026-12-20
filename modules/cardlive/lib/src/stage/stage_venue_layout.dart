import 'package:vector_math/vector_math.dart' as v;

/// 固定大小的演播厅，按台面边界和模型间距计算可用站位。
abstract final class StageVenueLayout {
  static const judgeZ = 7.2;
  static const rowGap = 3.7;
  static const columnGap = 3.4;
  static const stageWidth = 25.5;
  static const stageFrontZ = 4.0;
  static const backWallZ = -19.4;
  static const sideClearance = 2.2;
  static const frontClearance = 2.2;
  static const backClearance = 2.4;
  static const monsterFrontZ = stageFrontZ - frontClearance;
  static const columns = (stageWidth - sideClearance * 2) ~/ columnGap + 1;
  static const rows =
      (monsterFrontZ - (backWallZ + backClearance)) ~/ rowGap + 1;
  static const capacity = columns * rows;
  static const initialYaw = -0.38;
  static const initialPitch = 0.17;
  static const fullMessage = '舞台已满（$capacity/$capacity），请先让一只怪兽退场。';

  /// 中间优先，随后左右站位；成员退场不触发其他成员重新排队。
  static v.Vector3 slotPosition(int slot) {
    RangeError.checkValueInInterval(slot, 0, capacity - 1, 'slot');
    final column = slot % columns;
    final offset = column == 0
        ? 0
        : ((column + 1) ~/ 2) * (column.isOdd ? 1 : -1);
    return v.Vector3(
      offset * columnGap,
      0,
      monsterFrontZ - (slot ~/ columns) * rowGap,
    );
  }

  static v.Vector3 get wideTarget => v.Vector3(0, 1.8, -5);
  // 以表演区取景；不再为了容纳会场边角和所有椅子拉成远景。
  static v.Aabb3 get overviewBounds =>
      v.Aabb3.minMax(v.Vector3(-10, -0.9, -16.5), v.Vector3(10, 6, 4.5));
}
