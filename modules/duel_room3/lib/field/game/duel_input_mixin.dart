import 'dart:ui' show Offset, Size;

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';

import '../components/hand_fan/hand_fan_component.dart';
import '../components/phase_rail/phase_rail_component.dart';
import '../components/zone/zone_grid_component.dart';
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

  /// 手牌点击回调：手牌下标 + 卡号。
  void Function(int sequence, int code)? onHandCardTap;

  /// 对方手牌点击回调：下标 + 卡号。
  void Function(int sequence, int code)? onOpponentHandTap;

  /// 回合导轨点击回调：参数是阶段行号（0 = 抽卡 … 5 = 结束）。
  void Function(int phaseIndex)? onPhaseTap;

  /// 是否允许点导轨切阶段：由页面按「是否轮到我」每帧写入。
  bool canTapPhase = false;

  /// 最近一次 [handleTap] 的命中结果（调试用）。
  String? lastTapResult;

  /// 点击的**全局**坐标（页面用它把菜单锚到点击点 / 卡上）。
  void Function(Offset localPosition)? onTapLocal;

  /// 手牌第 [index] 张的卡心 → 屏幕逻辑像素（左上角原点）。
  Vector2? handCardScreenCenter(int index, Size viewportSize) {
    final local = handFanSelf.cardCenter(index);
    if (local == null) return null;
    final world = handFanSelf.position + local;
    return worldToScreen(
      worldPoint: world,
      viewportSize: Vector2(viewportSize.width, viewportSize.height),
      viewMatrix: camera.viewMatrix,
      projectionMatrix: camera.projectionMatrix,
    );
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
        lastTapResult = 'rail:' + phaseIndex.toString();
        onPhaseTap?.call(phaseIndex);
        return;
      }
    }
    final cardKey = zoneGrid.tapAt(ray);
    if (cardKey != null) {
      lastTapResult = 'card:$cardKey';
      return;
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
      lastTapResult = 'slot:' + best.id;
      onSlotTap?.call(best.id);
    } else {
      lastTapResult = 'none';
    }
  }
}
