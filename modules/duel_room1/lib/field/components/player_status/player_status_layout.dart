import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../util/duel_field_layout.dart';

/// 双方玩家状态卡（LP 芯片）的纯布局参数。
///
/// 我方停靠场地左下方、对方停靠右上方，使用上下 HUD 预留区。
class PlayerStatusLayout {
  PlayerStatusLayout._();

  /// 卡片尺寸（头像 + 玩家名 + LP）。
  static const cardWidth = 158.0;
  static const cardHeight = 72.0;

  /// 相机内容边界以场地外框为基准。
  static double get leftEdge => DuelFieldLayout.boardRect.left;
  static double get rightEdge => DuelFieldLayout.boardRect.right;

  /// 旧版兜底缩放：未注入布局规格时按安全区估算（保持 0.74~1.0）。
  static double _scale(Rect safe) => math.min(
    math.min(safe.height / 800, safe.width / 1120).clamp(.74, 1.0),
    math.min(safe.width * .36 / cardWidth, safe.height * .22 / cardHeight),
  );

  /// 宽度受限的桌面窗口为名牌留出空间。阶段轨道已占用的边距不重复计算。
  /// [scale] 由 [DuelRoomLayoutSpec.statusScale] 注入，缺省走兜底估算。
  static double horizontalReserve(
    Rect safe,
    double contentWidth, {
    double? scale,
  }) {
    const slotEdge = DuelFieldLayout.lastColX + DuelFieldLayout.slotWidth / 2;
    final resolved = scale != null && scale.isFinite && scale > 0
        ? scale
        : _scale(safe);
    final margin = cardWidth * resolved + 16;
    final fit = (safe.width / 2 - margin) / slotEdge;
    return math.max(
      24,
      math.min(safe.width * .15, (safe.width - contentWidth * fit) / 2),
    );
  }

  /// 以额外卡组外沿为锚，己方右边对齐左沿，对方左边对齐右沿。空间不足时
  /// 才限制位置，给同侧的手牌留出最小操作空间。
  static Rect screenRect({
    required bool isSelf,
    required Rect safeRect,
    required Offset extraEdge,
    double? scale,
    double? gap,
  }) {
    final resolvedGap =
        gap ?? math.min(8.0, safeRect.shortestSide * .025);
    final safe = safeRect.deflate(resolvedGap);
    final resolved = scale != null && scale.isFinite && scale > 0
        ? scale
        : _scale(safeRect);
    final w = cardWidth * resolved;
    final h = cardHeight * resolved;
    final left = (isSelf ? extraEdge.dx - w : extraEdge.dx).clamp(
      isSelf ? safe.left : safe.center.dx,
      (isSelf ? safe.center.dx : safe.right) - w,
    );
    final top = isSelf
        ? extraEdge.dy + resolvedGap
        : extraEdge.dy - resolvedGap - h;
    return Rect.fromLTWH(left, top.clamp(safe.top, safe.bottom - h), w, h);
  }

  static const padding = 10.0;
  static const avatarRadius = 18.0;
  static const avatarCenterX = 28.0;
  static const avatarCenterY = 33.0;
  static const labelCenterX = 99.0;
  static const nameCenterY = 20.0;
  static const lpCenterY = 45.0;
}
