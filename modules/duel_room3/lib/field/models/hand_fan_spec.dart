/// 己方手牌扇形（HUD 层）的设计稿规格。
///
/// 设计稿 `597:4513`「C/HandFan/Front 实例」五张卡的 `relativeTransform`
/// 实测：
///
/// | 卡 | 旋转 | AABB 宽×高 |
/// |----|------|------------|
/// | 1 | -17° | 118.7×138.6 |
/// | 2 | -10° | 107.2×131.5 |
/// | 3 | -3°  | 94.1×122.4  |
/// | 4 | +4°  | 96.0×123.9  |
/// | 5 | +11° | 108.9×132.6 |
///
/// AABB 会随旋转角放大（`W = w·cosθ + h·sinθ`），反解出来五张全是
/// **88×118** —— 之前直接拿 AABB 当卡面尺寸，才写成了「外圈卡更大」的
/// 假透视。
///
/// 主视图注解写死「HAND 6 // 扇形 · 6 张 / 36° / 7.2°」：相邻夹角固定
/// 7.2°（总张角 = (n−1)·7.2），卡心水平间距 54.6，卡心随 |k|² 下沉
/// （弧面），外缘比中心低 30。
///
/// 刻意与 `HandFanLayout` 分开：那个是 3D 抽牌落点的世界坐标几何
/// （卡 64×93、间距 72），改它会带偏 `Field3DLayout.handFanTarget`。
library;

abstract final class HandFanSpec {
  /// 卡面尺寸：扇形里所有卡一致，靠旋转成扇，不做透视放大。
  static const double cardW = 88;
  static const double cardH = 118;

  /// 相邻卡夹角（度）。
  static const double stepAngle = 7.2;

  /// 相邻卡心的水平间距（设计 px）。
  static const double centerGap = 54.6;

  /// 最外侧卡心相对中心卡心的下沉量（弧面）。
  static const double edgeDrop = 30;

  /// 扇形实例盒：上下界 = 中心卡顶 → 最外侧卡底角。
  static const double boxH = 159;

  /// 扇形最低点到画布底边的留白（设计稿最低点 y≈886，画布高 900）。
  static const double bottomInset = 14;

  /// 给定张数的总张角（度）。
  static double spanAngle(int count) =>
      count <= 1 ? 0 : stepAngle * (count - 1);
}
