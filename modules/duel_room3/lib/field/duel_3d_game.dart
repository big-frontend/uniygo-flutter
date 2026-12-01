import 'dart:async';
import 'dart:ui';

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';

import '../theme/cyber_skin.dart';
import 'components/arena_component.dart';
import 'components/camera_rig.dart';
import 'models/field_layout.dart';
import 'models/standee_state.dart';
import 'fx/effects_manager.dart';
import 'util/raycast_3d.dart';
import 'components/standee_controller.dart';
import 'components/zone_grid_component.dart';

/// 决斗 3D 场景主 Game（纯 flame_3d 单层渲染）。
///
/// 职责：场景装配（竞技场/地砖/灯光）、相机运镜驱动、屏幕点击 →
/// 射线拾取分发。不 import Riverpod / biz —— 由页面侧 Duel3DBridge
/// 把状态快照翻译成指令调进来。
class Duel3DGame extends FlameGame3D<World3D, CameraComponent3D> {
  Duel3DGame({required this.myController})
    : slots = Field3DLayout.buildSlots(myController),
      super(
        world: World3D(),
        camera: CameraComponent3D(
          position: Field3DLayout.defaultCameraPosition.clone(),
          target: Field3DLayout.defaultCameraTarget.clone(),
          fovY: Field3DLayout.defaultFovY,
        ),
      );

  /// 己方 controller（0/1）。离场落点按它区分己方/对方的侧区槽位。
  final int myController;

  /// 全部 32 个卡槽（布局期确定，整场复用）。
  final List<ZoneSlot3D> slots;

  final CameraRig cameraRig = CameraRig();
  late final ZoneGridComponent zoneGrid;
  late final StandeeController standees;
  late final EffectsManager effects;

  /// 卡槽 key → 立牌点击回调（优先于地砖点击）。由桥接层设置。
  void Function(String zoneKey)? onStandeeTap;

  /// 卡槽点击回调（参数为 [ZoneSlot3D.id]）。由桥接层设置。
  void Function(String slotId)? onSlotTap;

  /// 全局只初始化一次的 GpuBackend（幂等，cardlive 模式）：
  /// 渲染前必须预载全部 .shaderbundle，否则首帧材质抛异常。
  static Future<void>? _gpuBackendReady;

  /// 场景是否完成装配（onLoad 完成前 update 不得触碰 late 字段）。
  bool _sceneReady = false;

  /// onLoad 完成信号：桥接层（Duel3DBridge）与点击拾取经此过闸，
  /// 避免 zoneGrid/standees/effects 等 late 字段在装配前被触碰
  /// （进房瞬间服务器连发 MSG_START/MSG_UPDATE_DATA 时必现 LateError）。
  final Completer<void> _readyCompleter = Completer<void>();

  /// 场景装配完成（onLoad 结束）后完成。
  ///（命名避开 FlameGame.ready 生命周期方法。）
  Future<void> get sceneReady => _readyCompleter.future;

  /// 供页面层等待：GpuBackend 就绪后再挂载 GameWidget，
  /// 避免首帧渲染时 shader 尚未加载（Failed to initialize ShaderLibrary）。
  /// 失败后清空缓存允许重试（旧实现把失败 Future 缓存整个进程，
  /// 重进房间也无法恢复）。
  static Future<void> ensureGpuBackend() {
    final cached = _gpuBackendReady;
    if (cached != null) return cached;
    final future = GpuBackend.initialize();
    _gpuBackendReady = future;
    // 失败时复位缓存（不吞错：原 Future 仍以错误完成，调用方照常 catch）。
    future.catchError((_) {
      _gpuBackendReady = null;
      return null;
    });
    return future;
  }

  @override
  Color backgroundColor() => CyberPalette.voidBlack;

  /// 视口尺寸变化时重算透视 fovY（见 [Field3DLayout.fovYForAspect]）。
  ///
  /// 机位/俯角是设计稿反解出来的常量，**只有 fovY 随画幅变**：16:9 时
  /// 等于设计稿，手机 20:9 时场地放大到竖屏占比 72%（否则真机上场地
  /// 只占屏宽 43%，看起来又小又平）。用 `size` 而不是
  /// `camera.viewport.virtualSize`，避免相机还没响应 resize 时读旧值。
  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _applyFraming(size);
  }

  void _applyFraming(Vector2 size) {
    if (size.x <= 0 || size.y <= 0) return;
    final fov = Field3DLayout.fovYForAspect(size.x / size.y);
    if ((camera.fovY - fov).abs() > 0.01) camera.fovY = fov;
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await ensureGpuBackend();
    _applyFraming(size);
    zoneGrid = ZoneGridComponent(slots: slots);
    standees = StandeeController(slots: slots, myController: myController);
    effects = EffectsManager(camera: camera);
    // 离场落地：设计稿 `03 动效时间轴` 第 02/04 行的落点表现。
    // 送墓是「清白闪亮」，回卡组是「卡组顶下压 280ms」；
    // 回额外只收束变暗，不需要落点特效。
    standees.onExitLanded = (exit, ground) {
      switch (exit) {
        case StandeeExit.grave:
          effects.playGraveLanding(ground);
        case StandeeExit.deck:
          effects.playDeckTopPulse(ground);
        case StandeeExit.extra:
          break;
      }
    };
    await world.addAll([
      ArenaComponent(),
      zoneGrid,
      standees,
      effects,
      // 赛博双色侧光：品红（近端）+ 亮青（远端）。flame_3d 无平行光/IBL，
      // 点光按 1/d² 衰减；颜色刻意保留较高白度，避免卡图被染得太偏色。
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
    _sceneReady = true;
    if (!_readyCompleter.isCompleted) _readyCompleter.complete();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!_sceneReady) return;
    cameraRig.tick(camera, dt);
    effects.cameraPosition = camera.position;
  }

  /// 屏幕点击（逻辑像素）→ 射线拾取：优先立牌（后续接入），其次地砖。
  /// 场景未就绪（onLoad 未完成）时直接丢弃，避免触碰未初始化的
  /// late 字段（standees 等）。
  void handleTap(Offset screenPoint, Size viewportSize) {
    if (!_sceneReady) return;
    final ray = screenPointToRay(
      screenPoint: Vector2(screenPoint.dx, screenPoint.dy),
      viewportSize: Vector2(viewportSize.width, viewportSize.height),
      viewMatrix: camera.viewMatrix,
      projectionMatrix: camera.projectionMatrix,
    );
    // 优先命中立牌（立体卡体），其次地砖平面。
    final standeeKey = standees.hitTest(ray);
    if (standeeKey != null) {
      onStandeeTap?.call(standeeKey);
      return;
    }
    // 地砖平面求交（y=0）→ 找最近的槽位。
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
    if (best != null) onSlotTap?.call(best.id);
  }
}
