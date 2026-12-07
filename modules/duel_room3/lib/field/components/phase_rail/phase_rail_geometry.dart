import 'package:duelink/duelink.dart' show DuelPhase;

/// 阶段导轨的几何常量（**平铺**版），兼管「6 个阶段行的顺序」——
/// 设计稿导轨只有 6 格，协议枚举里多出来的 idle 归到抽卡阶段。
///
/// 导轨已经改成世界锚定、与场地共面（平铺在地面上），所以设计稿原始那块
/// 「上窄下宽的梯形 + 3D 厚度 + 底部投影」不再需要——透视由相机提供，
/// 贴图里画一个正矩形、行等分即可。
abstract final class PhaseRailGeometry {
  /// 实例盒宽（设计 px）：与设计稿 597:4461 的 360 一致。
  static const double boxW = 360;

  /// 实例盒高（设计 px）。
  static const double boxH = 470;

  /// 面板高（平铺后与实例盒同高）。
  static const double panelH = boxH;

  /// 行数：表头 1 行 + 6 个阶段。
  static const int rowCount = 7;

  /// 导轨的 6 个阶段行（顺序即设计稿从上到下）。
  static const List<DuelPhase> phases = [
    DuelPhase.dp,
    DuelPhase.sp,
    DuelPhase.m1,
    DuelPhase.bp,
    DuelPhase.m2,
    DuelPhase.ep,
  ];

  /// 阶段在导轨里的行号：idle 归到抽卡（0）。
  static int indexOf(DuelPhase phase) =>
      phases.indexOf(phase == DuelPhase.idle ? DuelPhase.dp : phase);

  /// 行边界（设计 px，自顶向下），[rowCount] + 1 条。
  ///
  /// 等分：平铺后行高不再随透视递增，行高 = boxH / rowCount。
  static final List<double> bounds = List<double>.generate(
    rowCount + 1,
    (i) => boxH * i / rowCount,
    growable: false,
  );

  /// 行高（设计 px）。
  static double get rowHeight => boxH / rowCount;

  /// 单行中心 y（设计 px），[row] 从 0 开始。
  static double rowCenter(int row) => boxH * (row + 0.5) / rowCount;
}
