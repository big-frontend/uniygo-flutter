import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Color, Offset, Size;

import 'package:duelink/duelink.dart' show DuelPhase;
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

import '../components/arena_component.dart';
import '../components/card/card_state.dart';
import '../components/center_timer_component.dart';
import '../components/debug/camera_debug_control.dart';
import '../components/hand_fan/hand_fan_component.dart';
import '../components/phase_rail/phase_rail_component.dart';
import '../components/player_status/player_status_component.dart';
import '../components/player_status/player_status_spec.dart';
import '../components/zone/zone_grid_component.dart';
import '../fx/battle_panel_component.dart';
import '../fx/effects_manager.dart';
import '../models/card_menu_request.dart';
import '../models/field_layout.dart';

const _defaultSelfLabel = 'DUELIST  ·  LP 8000';
const _defaultOppLabel = 'NEON_RIVAL  ·  LP 8000';

/// 场地/HUD 组件装配、中央计时、名牌文案与卡片菜单。
mixin DuelSceneMixin on FlameGame3D<World3D, CameraComponent3D> {
  int get myController;
  List<ZoneSlot3D> get slots;
  bool get enableCameraDebug;
  String get cardMenuOverlayName;

  void Function(String zoneKey)? get onFieldCardTap;
  void Function(int sequence, int code)? get onHandCardTap;
  void Function(int sequence, int code)? get onOpponentHandTap;

  Vector2? handCardScreenCenter(int index, Size viewportSize);

  late final ZoneGridComponent zoneGrid;
  late final EffectsManager effects;
  late final HandFanComponent handFanSelf;
  late final HandFanComponent handFanOpp;
  late final PhaseRailComponent phaseRail;
  late final PlayerStatusComponent oppPlate;
  late final PlayerStatusComponent selfPlate;
  late final BattlePanelComponent battlePanel;
  late final CenterTimerComponent centerTimer;
  late final CameraDebugControl cameraDebug;

  bool _sceneReady = false;
  bool get isSceneReady => _sceneReady;
  final Completer<void> _readyCompleter = Completer<void>();
  Future<void> get sceneReady => _readyCompleter.future;

  String _pendingTimer = '';
  bool _pendingTimerMine = true;

  String _selfLabel = _defaultSelfLabel;
  String _oppLabel = _defaultOppLabel;

  String get selfLabel => _selfLabel;
  set selfLabel(String value) {
    if (value == _selfLabel) return;
    _selfLabel = value;
    if (_sceneReady) selfPlate.label = value;
  }

  String get oppLabel => _oppLabel;
  set oppLabel(String value) {
    if (value == _oppLabel) return;
    _oppLabel = value;
    if (_sceneReady) oppPlate.label = value;
  }

  final ValueNotifier<CardMenuRequest?> cardMenu = ValueNotifier(null);

  void setTimer(String label, {bool mine = true}) {
    _pendingTimer = label;
    _pendingTimerMine = mine;
    if (!_sceneReady) return;
    centerTimer
      ..setLabel(label)
      ..setMine(mine);
  }

  void openCardMenu(CardMenuRequest request) {
    if (!overlays.isActive(cardMenuOverlayName)) {
      overlays.add(cardMenuOverlayName);
    }
    cardMenu.value = request;
  }

  void closeCardMenu() {
    if (cardMenu.value == null) return;
    cardMenu.value = null;
    if (overlays.isActive(cardMenuOverlayName)) {
      overlays.remove(cardMenuOverlayName);
    }
  }

  /// 手牌菜单跟随：扇形重排时锚点跟着卡走。
  void followCardMenu() {
    final request = cardMenu.value;
    final index = request == null ? null : request.handIndex;
    if (index == null) return;
    final projected = handCardScreenCenter(index, Size(size.x, size.y));
    if (projected == null) return;
    final anchor = Offset(projected.x.toDouble(), projected.y.toDouble());
    if ((anchor - request!.anchor).distance < 2) return;
    cardMenu.value = request.copyWith(anchor: anchor);
  }

  /// onLoad 里 GPU 就绪、framing 之后调用。
  Future<void> assembleScene() async {
    zoneGrid = ZoneGridComponent(slots: slots, myController: myController);
    zoneGrid.onCardTap = (key) => onFieldCardTap?.call(key);
    effects = EffectsManager(camera: camera);

    const handWpp = 0.0084;
    const handY = 0.10;
    handFanSelf = HandFanComponent(
      codes: const [],
      worldPerDesignPx: handWpp,
      selfSide: true,
      layFlat: true,
    );
    handFanSelf.onCardTap = (seq, code) => onHandCardTap?.call(seq, code);
    handFanSelf.rotation = NotifyingQuaternion.euler(0, -math.pi / 2, 0);
    handFanSelf.position = Vector3(0, handY, Field3DLayout.fieldD / 2 + 0.45);

    handFanOpp = HandFanComponent(
      codes: const [],
      worldPerDesignPx: handWpp,
      selfSide: false,
      layFlat: true,
    );
    handFanOpp.onCardTap = (seq, code) => onOpponentHandTap?.call(seq, code);
    handFanOpp.rotation = NotifyingQuaternion.euler(0, -math.pi / 2, 0);
    handFanOpp.position = Vector3(0, handY, -Field3DLayout.fieldD / 2 - 0.45);

    const railDisplayW = 150.0;
    const railWpp = 0.00417;
    const railW = railDisplayW * railWpp;
    phaseRail = PhaseRailComponent(
      turn: 1,
      phase: DuelPhase.dp,
      displayWidth: railDisplayW,
      worldPerDesignPx: railWpp,
      position: Vector3(
        Field3DLayout.fieldW / 2 + 0.05 + railW / 2,
        0.012,
        1.2,
      ),
    );

    const plateWpp = 0.0071;
    const plateW = PlayerStatusSpec.plateW * plateWpp;
    const plateH = PlayerStatusSpec.plateH * plateWpp;
    oppPlate = PlayerStatusComponent(
      label: _oppLabel,
      accent: PlayerStatusSpec.oppAccent,
      worldPerDesignPx: plateWpp,
      position: Vector3(
        Field3DLayout.fieldW / 2 - plateW / 2,
        0.012,
        -Field3DLayout.fieldD / 2 - plateH / 2,
      ),
    );
    selfPlate = PlayerStatusComponent(
      label: _selfLabel,
      accent: PlayerStatusSpec.selfAccent,
      worldPerDesignPx: plateWpp,
      position: Vector3(
        -Field3DLayout.fieldW / 2 + plateW / 2,
        0.012,
        Field3DLayout.fieldD / 2 + plateH / 2,
      ),
    );

    zoneGrid.onExitLanded = (exit, ground) {
      switch (exit) {
        case CardExit.grave:
          effects.playGraveLanding(ground);
        case CardExit.deck:
          effects.playDeckTopPulse(ground);
        case CardExit.extra:
          break;
      }
    };

    await world.addAll([
      ArenaComponent(),
      zoneGrid,
      effects,
      phaseRail,
      oppPlate,
      selfPlate,
      cameraDebug = CameraDebugControl(
        camera: camera,
        showAxes: enableCameraDebug,
      ),
      handFanOpp,
      handFanSelf,
      battlePanel = BattlePanelComponent(camera: camera),
      centerTimer = CenterTimerComponent(
        position: Vector3(0, 0.03, 0),
      ),
      LightComponent.ambient(color: const Color(0xFF8E9AD6), intensity: 0.54),
      LightComponent.point(
        position: Vector3(3.2, 6, 4),
        color: const Color(0xFFFF6FB0),
        intensity: 58,
      ),
      LightComponent.point(
        position: Vector3(-3.2, 4.5, -5),
        color: const Color(0xFF6BE9FF),
        intensity: 42,
      ),
    ]);

    effects.setupLpToast(
      selfAnchor: Vector3(
        selfPlate.position.x,
        selfPlate.position.y + 0.45,
        selfPlate.position.z,
      ),
      oppAnchor: Vector3(
        oppPlate.position.x,
        oppPlate.position.y + 0.45,
        oppPlate.position.z,
      ),
      selfPlayer: myController,
    );

    _sceneReady = true;
    setTimer(_pendingTimer, mine: _pendingTimerMine);
    if (!_readyCompleter.isCompleted) _readyCompleter.complete();
  }
}
