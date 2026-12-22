import 'package:duel_room1/layout/duel_room_layout.dart';
import 'package:flutter/painting.dart';

/// 卡详情抽屉宽度：以卡图宽度为上限（不再固定 440），
/// 只留卡图 + 左右内边距(14×2) + 描边(1.6×2) 的宽度。
double cardDetailDrawerWidth(DuelRoomLayoutSpec spec) {
  final desiredCardWidth = 206.0;
  return desiredCardWidth + 14.0 * 2 + 1.6 * 2;
}

Rect cardDetailDrawerRect(DuelRoomLayoutSpec spec) {
  final left = (spec.safeRect.left + spec.panelGap)
      .clamp(spec.safeRect.left, spec.safeRect.right)
      .toDouble();
  final top = 124.0 > spec.safeRect.top + spec.topHudHeight + 8
      ? 124.0
      : spec.safeRect.top + spec.topHudHeight + 8;
  final bottomInset = 160.0 > spec.safePadding.bottom + spec.panelGap
      ? 160.0
      : spec.safePadding.bottom + spec.panelGap;
  final rightEdge = (left + cardDetailDrawerWidth(spec))
      .clamp(left, spec.safeRect.right)
      .toDouble();
  final bottom = (spec.viewport.height - bottomInset)
      .clamp(top, spec.safeRect.bottom)
      .toDouble();
  return Rect.fromLTRB(left, top, rightEdge, bottom);
}
