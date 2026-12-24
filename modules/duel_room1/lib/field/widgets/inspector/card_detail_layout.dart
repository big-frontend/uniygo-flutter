import 'dart:math' as math;

import 'package:duel_room1/duel_room_layout.dart';
import 'package:flutter/painting.dart';

/// 卡详情抽屉宽度：以卡图宽度为上限（不再固定 440），
/// 只留卡图 + 左右内边距(14×2) + 描边(1.6×2) 的宽度。
double cardDetailDrawerWidth(DuelRoomLayoutSpec spec) {
  // 桌面基准卡图宽 300，随屏高等比缩放。
  final desiredCardWidth = switch (spec.profile) {
    DuelViewport.phone => 146 * spec.profileScale,
    DuelViewport.tablet => 214 * spec.profileScale,
    DuelViewport.desktop => 300 * spec.scale,
  };
  final s = spec.uiScale;
  return desiredCardWidth + 14.0 * s * 2 + 1.6 * spec.scale * 2;
}

/// 保持 59:86 卡图比例，同时为属性和效果文字留出首屏空间。
double cardDetailMaxCardWidth(DuelRoomLayoutSpec spec) {
  final s = spec.uiScale;
  final rect = cardDetailDrawerRect(spec);
  final fraction = switch (spec.profile) {
    DuelViewport.phone => .40,
    DuelViewport.tablet => .45,
    DuelViewport.desktop => .50,
  };
  final available = rect.width - 28 * s - 3.2 * spec.scale;
  return math.max(0, math.min(available, rect.height * fraction * 59 / 86));
}

Rect cardDetailDrawerRect(DuelRoomLayoutSpec spec) {
  // 走左侧边缘锚点：顶部贴安全区，底部让出核心舞台下方的 HUD 带
  // （手牌 + LP 名牌），任何档位都不会盖住左下名牌。
  final width = cardDetailDrawerWidth(
    spec,
  ).clamp(0.0, spec.safeRect.width).toDouble();
  return spec.leftEdgeAnchor(width);
}
