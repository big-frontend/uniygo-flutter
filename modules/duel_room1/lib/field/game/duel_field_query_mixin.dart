import 'package:biz/duel/models/field_zone_key.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../components/phase_rail/phase_rail_layout.dart';
import '../models/flame_field_snapshot.dart';
import '../util/duel_field_layout.dart';

/// 区域/卡牌坐标查询：卡槽 key → 棋盘坐标、槽位屏幕矩形。
mixin DuelFieldQueryMixin on FlameGame {
  FlameFieldSnapshot get snapshot;

  Offset worldToWidget(Vector2 point);

  Vector2? boardPositionForZoneKey(String zoneKey) {
    final parsed = parseZoneKey(zoneKey);
    if (parsed == null) return null;
    final controller = parsed.controller;
    final zone = parsed.zone;
    final sequence = parsed.sequence;

    const colX = DuelFieldLayout.colX;
    final isSelf = controller == snapshot.myController;

    if (zone == 4) {
      if (sequence == 5) return Vector2(isSelf ? -84 : 84, 0);
      if (sequence == 6) return Vector2(isSelf ? 84 : -84, 0);
      if (sequence < 0 || sequence > 4) return null;
      return Vector2(
        colX[1 + (isSelf ? sequence : 4 - sequence)],
        isSelf ? DuelFieldLayout.monsterY : -DuelFieldLayout.monsterY,
      );
    }

    if (zone == 8) {
      if (sequence == 5) {
        return Vector2(
          isSelf ? colX[0] : colX[6],
          isSelf ? DuelFieldLayout.monsterY : -DuelFieldLayout.monsterY,
        );
      }
      if (sequence < 0 || sequence > 4) return null;
      return Vector2(
        colX[1 + (isSelf ? sequence : 4 - sequence)],
        isSelf ? DuelFieldLayout.stY : -DuelFieldLayout.stY,
      );
    }

    return null;
  }

  Vector2? worldPositionForZoneKey(String zoneKey) =>
      boardPositionForZoneKey(zoneKey);

  Rect phaseActionButtonRect() {
    final zoom = camera.viewfinder.zoom;
    final center = worldToWidget(
      Vector2(
        PhaseRailLayout.centerX,
        PhaseRailLayout.centerY + PhaseRailLayout.actionButtonCenterY,
      ),
    );
    return Rect.fromCenter(
      center: center,
      width: PhaseRailLayout.actionButtonWidth * zoom,
      height: PhaseRailLayout.actionButtonHeight * zoom,
    );
  }

  Rect deckSlotWidgetRect(bool isSelf) {
    final zoom = camera.viewfinder.zoom;
    final boardPos = DuelFieldLayout.deckSlotPos(isSelf: isSelf);
    final center = worldToWidget(Vector2(boardPos.dx, boardPos.dy));
    return Rect.fromCenter(
      center: center,
      width: DuelFieldLayout.slotWidth * zoom,
      height: DuelFieldLayout.slotHeight * zoom,
    );
  }
}
