import '../../util/duel_field_layout.dart';

/// 双方玩家状态卡（LP 芯片）的纯布局参数。
///
/// 位置参考 r3：分别贴靠各自的额外卡组外侧——我方在左下额外卡组
/// 左侧、对方在右上额外卡组右侧，纵向对齐额外卡组所在行。
/// 两张卡都落在相机内容范围内（世界高度 510 → 半高 255）。
class PlayerStatusLayout {
  PlayerStatusLayout._();

  /// 卡片尺寸（头像 + 玩家名 + LP）。
  static const cardWidth = 150.0;
  static const cardHeight = 104.0;

  /// 卡片内缘与棋盘左右外沿的间隙。
  static const boardGap = 8.0;

  /// 我方卡中心 x：棋盘左沿外侧（紧邻我方左下额外卡组）。
  static const double selfCenterX =
      -(DuelFieldLayout.lastColX +
          DuelFieldLayout.slotWidth / 2 +
          boardGap +
          cardWidth / 2); // -(252 + 34 + 8 + 75) = -369

  /// 对方卡中心 x：棋盘右沿外侧（紧邻对方右上额外卡组）。
  static const double oppCenterX = -selfCenterX; // 369

  /// 两张卡中心 y：分别与各自额外卡组所在行对齐。
  static const double selfCenterY = DuelFieldLayout.stY; // 200
  static const double oppCenterY = -DuelFieldLayout.stY; // -200

  /// 状态卡外沿（相机内容宽度需要覆盖到两侧）。
  static double get leftEdge => selfCenterX - cardWidth / 2; // -444
  static double get rightEdge => oppCenterX + cardWidth / 2; // 444

  // ── 卡内布局（相对卡片左上角的局部坐标）──
  static const padding = 10.0;
  static const avatarRadius = 16.0;

  /// 头像圆心 y（局部）。
  static const avatarCenterY = 24.0;

  /// 名字中心 y（局部）。
  static const nameCenterY = 56.0;

  /// LP 数字中心 y（局部）。
  static const lpCenterY = 84.0;
}
