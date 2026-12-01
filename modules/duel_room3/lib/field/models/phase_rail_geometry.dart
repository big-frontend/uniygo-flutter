/// 右侧阶段导轨的几何模型（设计稿实例 `597:4461`）。
///
/// 设计稿是一块**有 3D 厚度**的梯形面板：正面梯形，左缘一条亮青竖条
/// （受光面），右缘一条近黑竖条（背光面），底边再压一道黑色投影。
/// 全部尺寸都在「实例盒 360×470」的局部坐标系里，单位设计 px；
/// 渲染时统一乘 `s`。
///
/// 实例盒里真正画出来的只有 x 33.6..328 / y 0..446 那块梯形，
/// 右侧 32px 与底部 24px 留给 3D 厚度。盒子的右缘落在画布 x=1596，
/// 也就是右侧那一列（右上工具栏右缘 1590）的基准线。
library;

abstract final class PhaseRailGeometry {
  /// 实例盒（含 3D 厚度余量）。
  static const double boxW = 360;
  static const double boxH = 470;

  /// 实例盒在 1600×900 画布里的位置。
  static const double boxLeft = 1236;
  static const double boxRight = boxLeft + boxW;

  /// 梯形四角：顶边 111.8 宽、底边 149 宽，两条斜边都向右下斜。
  static const double topL = 33.6;
  static const double topR = 145.4;
  static const double botL = 179;
  static const double botR = 328;

  /// 正面梯形的总高（不含底部投影的 24px 余量）。
  static const double panelH = 446;

  /// 表头分隔线（第一条行线）的位置。
  static const double headerH = 40.09;

  /// 6 格行高：设计稿里越靠下越高（透视）。
  static const List<double> rowHeights = [
    54.42,
    58.86,
    63.84,
    69.51,
    75.95,
    83.33,
  ];

  /// 行边界（相对面板顶边），7 个：表头线 + 6 行的下边。
  static final List<double> bounds = () {
    final out = <double>[headerH];
    for (final v in rowHeights) {
      out.add(out.last + v);
    }
    return List<double>.unmodifiable(out);
  }();

  /// 面板左斜边在高度 [y]（相对面板顶边）处的 x。
  static double leftAt(double y) => topL + (botL - topL) * (y / panelH);

  /// 面板右斜边在高度 [y] 处的 x。
  static double rightAt(double y) => topR + (botR - topR) * (y / panelH);

  /// 第 [index] 行的竖直中心（相对面板顶边）。
  static double rowCenterY(int index) => bounds[index] + rowHeights[index] / 2;

  /// 第 [index] 行的水平中心：左右两条斜边的中点。
  static double rowCenterX(int index) {
    final y = rowCenterY(index);
    return (leftAt(y) + rightAt(y)) / 2;
  }

  /// 行内文字块的上边：设计稿实测 = 行中心 − 5.5（6 行都是这个关系）。
  ///
  /// 整块居中会让字贴住上方的分隔线，看起来偏上。
  static double rowTextTop(int index) => rowCenterY(index) - 5.5;

  /// 面板左缘与场地右缘的设计间距：25px。
  ///
  /// 这是「导轨贴着场地」的依据——导轨离场地的距离在画布变宽时**不能**
  /// 跟着屏幕右缘走，否则宽屏上会拉开到 265px（见 `duel_hud_layer.dart`
  /// 里的 `rightColumn`）。
  static const double gapToField = 25;
}
