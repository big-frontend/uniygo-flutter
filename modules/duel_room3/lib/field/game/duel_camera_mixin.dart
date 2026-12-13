import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';

import '../components/camera_rig.dart';
import '../components/debug/camera_debug_control.dart';
import '../fx/effects_manager.dart';
import '../models/camera_shot.dart';
import '../models/field_layout.dart';

/// 相机运镜 / 视口 framing / 环视控制。
mixin DuelCameraMixin on FlameGame3D<World3D, CameraComponent3D> {
  final CameraRig cameraRig = CameraRig();

  CameraDebugControl get cameraDebug;
  EffectsManager get effects;
  bool get isSceneReady;

  /// 环视控制（拖拽 / 滚轮 / 按钮改机位）。
  CameraDebugControl get orbit => cameraDebug;

  /// 预设机位：俯视（默认）/ 我方手牌 / 对方场地。
  ///
  /// 3D 场地的卡在透视下偏小，固定机位比自由环视更实用（room1 是 2D 固定
  /// 视角，读牌天然清楚）。走 cameraRig 的缓动，不瞬移。
  CameraPreset currentPreset = CameraPreset.overview;

  void applyPreset(CameraPreset preset) {
    currentPreset = preset;
    // 预设机位是「整体换机位」：让环视控制重新反解球坐标，否则下一次拖拽
    // 会从旧机位参数接着算，画面会跳一下。
    cameraDebug.markUnsynced();
    switch (preset) {
      case CameraPreset.overview:
        cameraRig.flyHome();
      case CameraPreset.selfHand:
        cameraRig.flyTo(
          CameraShot(
            position: Vector3(0, 2.0, 4.2),
            target: Vector3(0, 0.1, Field3DLayout.fieldD / 2 + 0.35),
            duration: 0.55,
          ),
        );
      case CameraPreset.oppField:
        cameraRig.flyTo(
          CameraShot(
            position: Vector3(0, 2.4, 3.0),
            target: Vector3(0, 0.1, -Field3DLayout.monsterRowZ - 0.4),
            duration: 0.55,
          ),
        );
    }
  }

  /// 回默认机位，并让环视控制重新反解球坐标。
  void resetCamera() {
    cameraRig.snapToDefault(camera);
    cameraDebug.markUnsynced();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    applyFraming(size);
  }

  /// 视口尺寸变化时重算透视 fovY（见 [Field3DLayout.fovYForAspect]）。
  void applyFraming(Vector2 size) {
    if (size.x <= 0 || size.y <= 0) return;
    final aspect = size.x / size.y;
    final fov = Field3DLayout.fovYForAspect(aspect);
    if ((camera.fovY - fov).abs() > 0.01) camera.fovY = fov;
  }

  /// 每帧推进相机运镜，并把相机位置交给特效层做 billboard。
  void tickCamera(double dt) {
    cameraRig.tick(camera, dt);
    effects.cameraPosition = camera.position;
  }
}
