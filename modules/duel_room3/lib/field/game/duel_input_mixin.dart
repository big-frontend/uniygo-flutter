import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flame_3d/camera.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flame_3d/game.dart';

import '../components/hand_fan/hand_fan_component.dart';
import '../components/phase_rail/phase_rail_component.dart';
import '../components/zone/zone_grid_component.dart';
import '../models/card_menu_request.dart';
import '../models/field_layout.dart';
import '../util/raycast_3d.dart';

/// 屏幕点击 → 射线拾取，以及手牌菜单锚点。
mixin DuelInputMixin on FlameGame3D<World3D, CameraComponent3D> {
  HandFanComponent get handFanSelf;
  HandFanComponent get handFanOpp;
  PhaseRailComponent get phaseRail;
  ZoneGridComponent get zoneGrid;
  List<ZoneSlot3D> get slots;
  bool get isSceneReady;

  /// 卡槽 key → 立牌点击回调（优先于地砖点击）。
  void Function(String zoneKey)? onFieldCardTap;

  /// 卡槽点击回调（参数为 [ZoneSlot3D.id]）。
  void Function(String slotId)? onSlotTap;
  void Function()? onBlankTap;

  /// 卡片菜单请求（菜单跟随手牌用；由 [DuelSceneMixin] 提供）。
  ValueNotifier<CardMenuRequest?> get cardMenu;

  /// 卡片菜单请求（菜单跟随手牌用；由 [DuelSceneMixin] 提供）。

  /// 手牌点击回调：手牌下标 + 卡号。
  void Function(int sequence, int code)? onHandCardTap;

  /// 对方手牌点击回调：下标 + 卡号。
  void Function(int sequence, int code)? onOpponentHandTap;

  /// 手牌副操作（右键）：直接检视，不弹操作菜单（对齐 room1 的
  /// `onHandCardSecondaryTap`）。
  void Function(int sequence, int code)? onHandCardSecondaryTap;

  /// 场上卡副操作（右键）：直接检视。
  void Function(String zoneKey)? onFieldCardSecondaryTap;

  /// 回合导轨点击回调：参数是阶段行号（0 = 抽卡 … 5 = 结束）。
  void Function(int phaseIndex)? onPhaseTap;

  /// 是否允许点导轨切阶段：由页面按「是否轮到我」每帧写入。
  bool canTapPhase = false;

  /// 最近一次 [handleTap] 的命中结果（调试用）。
  String? lastTapResult;

  /// 点击的**全局**坐标（页面用它把菜单锚到点击点 / 卡上）。
  void Function(Offset localPosition)? onTapLocal;

  /// 手牌第 [index] 张的卡心 → 屏幕逻辑像素（左上角原点）。
  ///
  /// [HandFanComponent.cardCenter] 给的是扇形**局部**坐标：扇形整体绕 Y 转了
  /// -90°（手牌平铺朝上）。直接 position + local 会忽略这层旋转，投影点被甩
  /// 到别处——菜单跟着卡走时就会飘到屏幕角落（实测：点手牌，菜单跑右下角）。
  /// 手牌第 [index] 张的屏幕矩形（四个角投影后取包围盒）。
  ///
  /// 菜单要「贴在卡上方」，锚点必须来自卡的真实屏幕位置；直接用卡片四角
  /// 投影，平铺/立牌两种布局都适用，也不依赖相机是否朝向手牌平面。
  Rect? handCardScreenRect(int index, Size viewportSize) {
    final corners = handFanSelf.cardWorldCorners(index);
    if (corners == null) return null;
    return _projectBbox(corners, viewportSize);
  }

  /// 场上卡槽 [zoneKey] 的屏幕矩形（卡四角投影后取包围盒）。
  ///
  /// 立牌会按表示形式绕 Y 转 90°，所以角点用卡自身的旋转来算，不能只取
  /// 「卡心 ± 半宽/半高」。
  Rect? fieldCardScreenRect(String zoneKey, Size viewportSize) {
    final center = zoneGrid.slotCardCenter(zoneKey);
    if (center == null) return null;
    final card = zoneGrid.at(zoneKey);
    final rotation = card?.rotation;
    final hw = Field3DLayout.cardW / 2;
    final hh = Field3DLayout.cardH / 2;
    final corners = <Vector3>[
      for (final dx in [-hw, hw])
        for (final dy in [-hh, hh])
          center +
              (rotation == null
                  ? Vector3(dx, 0, dy)
                  : rotation.rotated(Vector3(dx, 0, dy))),
    ];
    return _projectBbox(corners, viewportSize);
  }

  /// 世界点集合 → 屏幕包围盒（任一点投影失败返回 null）。
  Rect? _projectBbox(List<Vector3> points, Size viewportSize) {
    double? left, top, right, bottom;
    for (final point in points) {
      final p = worldToScreen(
        worldPoint: point,
        viewportSize: Vector2(viewportSize.width, viewportSize.height),
        viewMatrix: camera.viewMatrix,
        projectionMatrix: camera.projectionMatrix,
      );
      if (p == null) continue;
      left = left == null ? p.x : math.min(left, p.x);
      top = top == null ? p.y : math.min(top, p.y);
      right = right == null ? p.x : math.max(right, p.x);
      bottom = bottom == null ? p.y : math.max(bottom, p.y);
    }
    if (left == null || top == null || right == null || bottom == null) {
      return null;
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  Vector2? handCardScreenCenter(int index, Size viewportSize) {
    final local = handFanSelf.cardCenter(index);
    if (local == null) return null;
    final world = handFanSelf.position + handFanSelf.rotation.rotated(local);
    return worldToScreen(
      worldPoint: world,
      viewportSize: Vector2(viewportSize.width, viewportSize.height),
      viewMatrix: camera.viewMatrix,
      projectionMatrix: camera.projectionMatrix,
    );
  }

  /// 手牌菜单跟随：扇形重排时锚点跟着卡顶/卡底走。
  ///
  /// 用卡片屏幕矩形（四角投影）而不是卡心：菜单要贴在卡上方，重排/出牌
  /// 让卡片变高变矮时，锚点必须跟着卡的**上沿**走，否则会飘进卡面。
  void followCardMenu() {
    final request = cardMenu.value;
    final index = request?.handIndex;
    if (index == null) return;
    final rect = handCardScreenRect(index, Size(size.x, size.y));
    if (rect == null) return;
    final anchor = Offset(rect.center.dx, rect.top);
    if ((anchor - request!.anchor).distance < 2 &&
        rect.bottom == request.cardBottom) {
      return;
    }
    cardMenu.value = request.copyWith(anchor: anchor, cardBottom: rect.bottom);
  }

  // ───────────────────────── 悬停（桌面/Web 手感）─────────────────────────

  /// 鼠标是否停在一个「可点」目标上：页面据此切换系统鼠标指针。
  ///
  /// 3D 场地没有 hover 反馈时，「点了没反应」几乎无法自查；room1 的 2D 场地
  /// 整套 MouseRegion + hover 高亮，这里补齐同等反馈。
  /// 懒初始化 + 可空存储：热重载新增字段时老实例上是 null，非空 final
  /// 字段会直接抛错（那会让整个指针反馈链路挂掉）。
  ValueNotifier<bool>? _hoverInteractive;

  ValueNotifier<bool> get hoverInteractive =>
      _hoverInteractive ??= ValueNotifier<bool>(false);

  /// 最近一次 hover 命中的目标（调试用）：hand:N / card:key / rail:N。
  String? lastHoverResult;

  /// 鼠标移动：射线拾取，给出「指到哪张卡/哪个槽」的反馈。
  ///
  /// 优先级与点击一致：手牌 > 场上卡 > 阶段导轨。
  void handleHover(Offset screenPoint, Size viewportSize) {
    if (!isSceneReady) return;
    final ray = screenPointToRay(
      screenPoint: Vector2(screenPoint.dx, screenPoint.dy),
      viewportSize: Vector2(viewportSize.width, viewportSize.height),
      viewMatrix: camera.viewMatrix,
      projectionMatrix: camera.projectionMatrix,
    );
    var handIndex = handFanSelf.hitTest(ray);
    if (handIndex == null) {
      // 悬停容错：与点击同一套偏移射线（±6/±8/±10 逻辑像素）。
      // 3D 透视下卡在屏幕上很小，正中打空时 room1 的 2D 手牌却能命中，
      // 「指着卡却没反馈」是两边手感差距最大的一条。
      for (final offset in const [
        Offset(6, 0),
        Offset(-6, 0),
        Offset(0, 6),
        Offset(0, -6),
        Offset(8, 8),
        Offset(-8, 8),
        Offset(8, -8),
        Offset(-8, -8),
      ]) {
        final tolerantRay = screenPointToRay(
          screenPoint: Vector2(
            screenPoint.dx + offset.dx,
            screenPoint.dy + offset.dy,
          ),
          viewportSize: Vector2(viewportSize.width, viewportSize.height),
          viewMatrix: camera.viewMatrix,
          projectionMatrix: camera.projectionMatrix,
        );
        handIndex = handFanSelf.hitTest(tolerantRay);
        if (handIndex != null) break;
      }
    }
    final cardKey = handIndex == null ? zoneGrid.hitTest(ray) : null;
    final phaseIndex = handIndex == null && cardKey == null && canTapPhase
        ? phaseRail.hitTest(ray)
        : null;

    handFanSelf.setHover(handIndex);
    zoneGrid.setHovered(cardKey);
    lastHoverResult = handIndex != null
        ? 'hand:$handIndex'
        : cardKey != null
        ? 'card:$cardKey'
        : phaseIndex != null
        ? 'rail:$phaseIndex'
        : null;
    final interactive =
        handIndex != null || cardKey != null || phaseIndex != null;
    if (hoverInteractive.value != interactive) {
      hoverInteractive.value = interactive;
    }
  }

  /// 鼠标离开画布 / 场景重置：清掉 hover 态。
  void clearHover() {
    if (!isSceneReady) return;
    handFanSelf.setHover(null);
    zoneGrid.setHovered(null);
    lastHoverResult = null;
    if (hoverInteractive.value) hoverInteractive.value = false;
  }

  /// 按下即给一次按压反馈（不等服务端回包）。
  void pressAt(Offset screenPoint, Size viewportSize) {
    if (!isSceneReady) return;
    final ray = screenPointToRay(
      screenPoint: Vector2(screenPoint.dx, screenPoint.dy),
      viewportSize: Vector2(viewportSize.width, viewportSize.height),
      viewMatrix: camera.viewMatrix,
      projectionMatrix: camera.projectionMatrix,
    );
    final handIndex = handFanSelf.hitTest(ray);
    if (handIndex != null) {
      handFanSelf.press(handIndex);
      return;
    }
    final cardKey = zoneGrid.hitTest(ray);
    if (cardKey != null) zoneGrid.pressKey(cardKey);
  }

  /// 副操作（右键 / 辅助点击）：手牌 > 场上卡，直接检视。
  ///
  /// 主点击走「弹操作菜单」，副操作走「看这张卡是什么」——room1 的 2D
  /// 手牌栏有右键检视，3D 这边补齐同一套手感。返回是否命中。
  bool handleSecondaryTap(Offset screenPoint, Size viewportSize) {
    if (!isSceneReady) return false;
    final ray = screenPointToRay(
      screenPoint: Vector2(screenPoint.dx, screenPoint.dy),
      viewportSize: Vector2(viewportSize.width, viewportSize.height),
      viewMatrix: camera.viewMatrix,
      projectionMatrix: camera.projectionMatrix,
    );
    final handIndex = handFanSelf.hitTest(ray);
    if (handIndex != null) {
      final codes = handFanSelf.codes;
      if (handIndex < codes.length) {
        lastTapResult = 'secondary-hand:$handIndex';
        onHandCardSecondaryTap?.call(handIndex, codes[handIndex]);
        return true;
      }
    }
    final cardKey = zoneGrid.hitTest(ray);
    if (cardKey != null) {
      lastTapResult = 'secondary-card:$cardKey';
      onFieldCardSecondaryTap?.call(cardKey);
      return true;
    }
    return false;
  }

  void handleTap(Offset screenPoint, Size viewportSize) {
    if (!isSceneReady) return;
    final ray = screenPointToRay(
      screenPoint: Vector2(screenPoint.dx, screenPoint.dy),
      viewportSize: Vector2(viewportSize.width, viewportSize.height),
      viewMatrix: camera.viewMatrix,
      projectionMatrix: camera.projectionMatrix,
    );
    final handIndex = handFanSelf.tapAt(ray);
    if (handIndex != null) {
      lastTapResult = 'hand:$handIndex';
      return;
    }
    final oppIndex = handFanOpp.tapAt(ray);
    if (oppIndex != null) {
      lastTapResult = 'opp-hand:$oppIndex';
      return;
    }
    if (canTapPhase) {
      var phaseIndex = phaseRail.hitTest(ray);
      // 3D 导轨很窄，机位/像素误差下容易看起来点到了但命中失败；
      // 再用行心投影做一层屏幕空间容错。
      phaseIndex ??= phaseRail.hitTestScreen(
        screenPoint: Vector2(screenPoint.dx, screenPoint.dy),
        viewportSize: Vector2(viewportSize.width, viewportSize.height),
        viewMatrix: camera.viewMatrix,
        projectionMatrix: camera.projectionMatrix,
      );
      if (phaseIndex != null) {
        lastTapResult = 'rail:$phaseIndex';
        onPhaseTap?.call(phaseIndex);
        return;
      }
    }
    final cardKey = zoneGrid.tapAt(ray);
    if (cardKey != null) {
      lastTapResult = 'card:$cardKey';
      return;
    }
    // 点击容错：正中打空时再打一圈 ±6/±8/±10 逻辑像素的偏移射线。
    //
    // 3D 是透视投影、卡在屏幕上偏小，差几个像素就打空；room1 的 2D 命中天然
    // 宽松，这是两边手感差距最大的一条。只补「手牌 / 场上卡」，避免误触导轨
    // 与槽位（那两者的行为会直接发指令）。
    for (final offset in const [
      Offset(6, 0),
      Offset(-6, 0),
      Offset(0, 6),
      Offset(0, -6),
      Offset(8, 8),
      Offset(-8, 8),
      Offset(8, -8),
      Offset(-8, -8),
      Offset(0, 10),
      Offset(0, -10),
    ]) {
      final tolerantRay = screenPointToRay(
        screenPoint: Vector2(
          screenPoint.dx + offset.dx,
          screenPoint.dy + offset.dy,
        ),
        viewportSize: Vector2(viewportSize.width, viewportSize.height),
        viewMatrix: camera.viewMatrix,
        projectionMatrix: camera.projectionMatrix,
      );
      final tolerantHand = handFanSelf.tapAt(tolerantRay);
      if (tolerantHand != null) {
        lastTapResult = 'hand:$tolerantHand(tolerance)';
        return;
      }
      final tolerantCard = zoneGrid.tapAt(tolerantRay);
      if (tolerantCard != null) {
        lastTapResult = 'card:$tolerantCard(tolerance)';
        return;
      }
    }
    final t = intersectPlaneY(ray, 0);
    if (t == null) return;
    final hit = ray.at(t);
    ZoneSlot3D? best;
    var bestDist = double.infinity;
    for (final slot in slots) {
      final dx = (hit.x - slot.center.x).abs();
      final dz = (hit.z - slot.center.z).abs();
      const halfW = Field3DLayout.cellW / 2 + 0.02;
      const halfD = Field3DLayout.cellD / 2 + 0.02;
      if (dx <= halfW && dz <= halfD) {
        final d = dx + dz;
        if (d < bestDist) {
          bestDist = d;
          best = slot;
        }
      }
    }
    if (best != null) {
      lastTapResult = 'slot:${best.id}';
      onSlotTap?.call(best.id);
    } else {
      lastTapResult = 'none';
      onBlankTap?.call();
    }
  }
}
