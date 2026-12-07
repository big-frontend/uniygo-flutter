import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';

import '../components/camera_rig.dart';
import '../components/debug/camera_debug_control.dart';
import '../fx/effects_manager.dart';
import '../models/field_layout.dart';

/// 相机运镜 / 视口 framing / 环视控制。
mixin DuelCameraMixin on FlameGame3D<World3D, CameraComponent3D> {
  final CameraRig cameraRig = CameraRig();

  CameraDebugControl get cameraDebug;
  EffectsManager get effects;
  bool get isSceneReady;

  /// 环视控制（拖拽 / 滚轮 / 按钮改机位）。
  CameraDebugControl get orbit => cameraDebug;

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
