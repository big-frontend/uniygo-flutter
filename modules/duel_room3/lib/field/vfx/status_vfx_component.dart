import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';

import '../components/camera_rig.dart';
import '../components/hand_fan/hand_fan_component.dart';
import '../components/zone/zone_grid_component.dart';
import '../models/field_layout.dart';
import 'board_vfx_component.dart';
import 'vfx_runtime.dart';

/// 与 `duelStatusProvider` 对应的状态动效组件：
/// Tag 换人（手牌重排/卡组顶翻开/槽位粒子）与 Match Kill（全场红闪 + 强震）。
class StatusVfxComponent extends Component3D {
  StatusVfxComponent({
    required this.runtime,
    required this.boardVfx,
    required this.zoneGrid,
    required this.slots,
    required this.handFanSelf,
    required this.handFanOpp,
    required this.cameraRig,
  });

  final VfxRuntime runtime;
  final BoardVfxComponent boardVfx;
  final ZoneGridComponent zoneGrid;
  final List<ZoneSlot3D> slots;
  final HandFanComponent handFanSelf;
  final HandFanComponent handFanOpp;
  final CameraRig cameraRig;

  /// Tag 换人（MSG_TAG_SWAP）：手牌重排 + 卡组顶翻开 + 卡组槽位粒子。
  void playTagSwap(int player, int myController) {
    final self = player == myController;
    (self ? handFanSelf : handFanOpp).playShuffle();
    final deckLabel = self ? 'self_deck' : 'opp_deck';
    final pile = zoneGrid.pileOf(deckLabel);
    pile?.playDeckTopPulse();
    pile?.playDeckTopFlip();
    final center = _slotGroundCenter(deckLabel);
    if (center == null) return;
    runtime.particles.burst(
      origin: center + Vector3(0, 0.18, 0),
      color: const ui.Color(0xFF9FE8FF),
      count: 12,
      speed: 1.5,
      life: 0.5,
    );
  }

  /// 对局终止（MSG_MATCH_KILL）：全场红闪 + 强震。
  void playMatchKill() {
    boardVfx.playImpactVfx(
      Vector3(0, 0.25, 0),
      color: const ui.Color(0xFFFF6B6B),
    );
    cameraRig.shake(intensity: 0.35, duration: 0.5);
  }

  Vector3? _slotGroundCenter(String slotLabel) {
    for (final slot in slots) {
      if (slot.label == slotLabel) return slot.center;
    }
    return null;
  }
}
