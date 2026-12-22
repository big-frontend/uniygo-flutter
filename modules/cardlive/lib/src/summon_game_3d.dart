import 'dart:math' as math;
import 'dart:ui';

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';
import 'package:resource_model/resource_model.dart';

/// 怪兽召唤演出的独立 3D 场景（透明 overlay 叠在 2D 场地上方）。
///
/// 与决斗场地的 Flame 游戏完全隔离：自己的 [World3D] +
/// [CameraComponent3D] + 灯光，默认只活一次演出（约
/// [GlbModelRig.summonDuration] 秒），演完经 [onDone] 通知页面移除
/// overlay；[loop] 为 true 时循环播放（cardlive 鉴赏模式）。
class SummonGame3D extends FlameGame3D<World3D, CameraComponent3D> {
  SummonGame3D({
    required this.dragonTarget,
    required this.onDone,
    this.loop = false,
    this.previewFov,
    this.metalColor,
    this.jointColor,
    this.glowColor,
    this.cardPassword,
    this.onReady,
  }) : super(
         world: World3D(),
         camera: CameraComponent3D(
           position: loop && previewFov != null
               ? Vector3(0, 0.6, 5.62)
               : Vector3(0, 1.6, 5.4),
           target: Vector3(0, -0.1, 0),
           fovY: 45,
         ),
       );

  /// 怪兽落地的世界坐标（由页面把卡槽屏幕坐标换算到 z=0 平面）。
  final Vector3 dragonTarget;

  /// 演出结束回调（页面移除 overlay）。[loop] 模式下不会被调用。
  final void Function() onDone;

  /// 鉴赏模式：演出循环播放。
  final bool loop;

  /// 鉴赏时模型落定后的视场角，留空时保持默认镜头。
  final double? previewFov;
  double _previewTime = 0;

  /// 可选换色（null 时用电子龙默认配色）。
  final Color? metalColor;
  final Color? jointColor;
  final Color? glowColor;

  /// 卡片密码，用于从 resource_model 加载 3D 模型。
  final int? cardPassword;

  /// 场景（含模型加载）就绪回调；鉴赏页用它收起 loading。
  final void Function()? onReady;

  /// 相机参数暴露给页面做屏幕→世界换算。
  static const double cameraDistance =
      5.5; // |(0,1.6,5.4) - (0,-0.1,0)| ≈ 5.66，取近似
  static const double fovYDegrees = 45;

  /// 屏幕坐标 → 相机注视平面（z=0）的世界坐标。
  ///
  /// 透视相机正对原点：可见高 h = 2·dist·tan(fov/2)，宽按 aspect 展开。
  static Vector3 screenToWorld(Offset screenPos, Size size) {
    final h = 2 * cameraDistance * math.tan(fovYDegrees * math.pi / 360);
    final w = h * (size.width / size.height);
    final worldX = (screenPos.dx / size.width - 0.5) * w;
    final worldY =
        (0.5 - screenPos.dy / size.height) * h - 0.1; // 对齐 camera target.y
    return Vector3(worldX, worldY, 0);
  }

  /// 全局只初始化一次的 GpuBackend（幂等）。
  ///
  /// flame_3d 要求渲染前 `await GpuBackend.initialize()`：它会异步预载所有
  /// `.shaderbundle`；漏掉时首帧材质会抛 "Shader library ... has not been
  /// loaded"。
  static Future<void>? _gpuBackendReady;

  /// 拿可用的 GpuBackend：失败时复位缓存，允许下一次重试。
  ///
  /// 原写法 `_gpuBackendReady ??= GpuBackend.initialize()` 会把**失败的
  /// Future** 缓存整个进程——首次失败（例如壳没开 FLTEnableFlutterGPU）
  /// 之后，即使补好配置、重新进入这个页面，也永远拿到同一个错误。
  static Future<void> _ensureGpuBackend() {
    final cached = _gpuBackendReady;
    if (cached != null) return cached;
    final future = GpuBackend.initialize();
    _gpuBackendReady = future;
    // 不吞错：原 Future 仍以错误完成，调用方照常 catch；这里只复位缓存。
    future.catchError((_) {
      _gpuBackendReady = null;
      return null;
    });
    return future;
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  void update(double dt) {
    super.update(dt);
    final fov = previewFov;
    if (!loop || fov == null || size.x <= 0 || size.y <= 0) return;

    // 升起时为头盔留出空间，落定后平滑推近。窄屏下为双翼和武器留出空间。
    _previewTime += dt;
    final t = ((_previewTime - GlbModelRig.summonDuration) / 0.6).clamp(
      0.0,
      1.0,
    );
    final vertical = lerpDouble(31, fov, t * t * (3 - 2 * t))!;
    // 让短边的视场角保持不变。透视投影下视口尺寸与半角正切成正比。
    camera.fovY = size.x >= size.y
        ? vertical
        : 360 /
              math.pi *
              math.atan(math.tan(vertical * math.pi / 360) * size.y / size.x);
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await _ensureGpuBackend();
    final closeUp = loop && previewFov != null;
    await world.addAll([
      // flame_3d 无 IBL：金属材质全靠直射光，而点光按 1/d² 衰减
      // （d≈5 时仅剩 ~1/25），强度需按这个量级给。
      LightComponent.ambient(intensity: closeUp ? 0.38 : 0.75),
      LightComponent.point(
        position: Vector3(2.5, 3.5, 3.5),
        intensity: closeUp ? 68 : 40,
      ),
      LightComponent.point(
        position: Vector3(-2.5, 1.0, -2.0),
        color: const Color(0xFF88AAFF),
        intensity: 22,
      ),
      if (closeUp)
        LightComponent.point(
          position: Vector3(-2.2, 1.8, 1.1),
          color: const Color(0xFFA2E4FF),
          intensity: 19,
        ),
      if (cardPassword != null)
        ResourceModel.createModelRig(
          password: cardPassword!,
          onCompleted: onDone,
          basePosition: dragonTarget,
          loop: loop,
          metalColor: metalColor,
          jointColor: jointColor,
          glowColor: glowColor,
        ),
    ]);
    onReady?.call();
  }
}
