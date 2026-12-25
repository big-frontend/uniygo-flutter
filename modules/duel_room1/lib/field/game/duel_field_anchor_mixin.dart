import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/playmat_anchor_data.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../components/phase_rail/phase_rail_layout.dart';
import '../util/duel_field_layout.dart';

/// Flutter 侧锚点上报：卡槽/阶段轨道屏幕矩形，页面据此定位弹层。
mixin DuelFieldAnchorMixin on FlameGame {
  DuelBoardState get boardState;

  ValueChanged<PlaymatAnchorData>? get onAnchorsChanged;

  double get columnStretch;
  double get columnExtension;
  Offset worldToWidget(Vector2 point);

  /// 上一次上报的锚点签名；首次上报前为 null。
  String? anchorSignature;

  /// 视口/相机变化时同步 LP toast 等屏幕空间组件的锚点与倍率。
  void syncLpComponents();

  static final Size _phaseRailSize = Size(
    PhaseRailLayout.turnBadgeWidth + 20,
    PhaseRailLayout.heightWithSurrenderBadgeAndButton + 20,
  );

  void emitAnchors() {
    syncLpComponents();
    final callback = onAnchorsChanged;
    if (callback == null || !hasLayout || size.x <= 0 || size.y <= 0) {
      return;
    }
    final anchorData = buildAnchorDataForSize(Size(size.x, size.y));
    if (anchorData.signature == anchorSignature) return;
    anchorSignature = anchorData.signature;
    callback(anchorData);
  }

  PlaymatAnchorData buildAnchorDataForSize(Size viewport) {
    final selfController = boardState.myController;
    final opponentController = 1 - selfController;
    final slotRects = <String, Rect>{};
    final zoom = camera.viewfinder.zoom;
    final slotW = DuelFieldLayout.slotWidth * zoom;
    final slotH = DuelFieldLayout.slotHeight * zoom;

    void addRect(String zoneKey, double boardX, double boardY) {
      final center = worldToWidget(Vector2(boardX * columnStretch, boardY));
      slotRects[zoneKey] = Rect.fromCenter(
        center: center,
        width: slotW,
        height: slotH,
      );
    }

    const colX = DuelFieldLayout.colX;
    const monsterY = DuelFieldLayout.monsterY;
    const stY = DuelFieldLayout.stY;

    addRect('opp_deck', colX[0], -stY);
    addRect('opp_grave', colX[0], -monsterY);
    addRect('opp_removed', colX[0], 0);
    addRect('opp_extra', colX[6], -stY);

    addRect('self_deck', colX[6], stY);
    addRect('self_grave', colX[6], monsterY);
    addRect('self_removed', colX[6], 0);
    addRect('self_extra', colX[0], stY);

    addRect('${selfController}_8_5', colX[0], monsterY);
    addRect('${opponentController}_8_5', colX[6], -monsterY);

    for (int i = 0; i < 5; i++) {
      addRect('${opponentController}_8_${4 - i}', colX[1 + i], -stY);
      addRect('${opponentController}_4_${4 - i}', colX[1 + i], -monsterY);
      addRect('${selfController}_4_$i', colX[1 + i], monsterY);
      addRect('${selfController}_8_$i', colX[1 + i], stY);
    }

    final emz1Rect = Rect.fromCenter(
      center: worldToWidget(Vector2(-84.0 * columnStretch, 0)),
      width: slotW,
      height: slotH,
    );
    final emz2Rect = Rect.fromCenter(
      center: worldToWidget(Vector2(84.0 * columnStretch, 0)),
      width: slotW,
      height: slotH,
    );
    slotRects['${selfController}_4_5'] = emz1Rect;
    slotRects['${opponentController}_4_6'] = emz1Rect;
    slotRects['${selfController}_4_6'] = emz2Rect;
    slotRects['${opponentController}_4_5'] = emz2Rect;

    final railCenter = worldToWidget(
      Vector2(
        PhaseRailLayout.centerX + columnExtension,
        PhaseRailLayout.centerY + PhaseRailLayout.actionButtonShift,
      ),
    );
    final phaseLampRect = Rect.fromCenter(
      center: railCenter,
      width: _phaseRailSize.width * zoom,
      height: _phaseRailSize.height * zoom,
    );

    return PlaymatAnchorData(
      slotRects: slotRects,
      phaseLampRect: phaseLampRect,
    );
  }
}
