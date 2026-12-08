import 'dart:async';
import 'dart:ui' show Color;

import 'package:biz/duel/field/card_confirm_state.dart';
import 'package:biz/duel/field/duel_field_state.dart';
import 'package:biz/duel/field/select_window_state.dart';
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/cyber_palette.dart';
import 'components/card/card_badges.dart';
import 'game/duel_camera_mixin.dart';
import 'game/duel_input_mixin.dart';
import 'game/duel_scene_mixin.dart';
import 'game/duel_3d_state_playback.dart';
import 'fx/digit_atlas.dart';
import 'models/field_layout.dart';
import 'util/card_texture_cache.dart';

/// 决斗 3D 场景主 Game（纯 flame_3d 单层渲染）。
///
/// 负责组合各 mixin 并管理 Game 生命周期 / Provider 订阅：
/// - [DuelSceneMixin]：场地与 HUD 装配、计时、名牌、卡片菜单
/// - [DuelCameraMixin]：相机运镜、framing、环视
/// - [DuelInputMixin]：屏幕点击 → 射线拾取
/// - [DuelStatePlayback]：状态 diff / tick 事件 → 3D 指令
class Duel3DGame extends FlameGame3D<World3D, CameraComponent3D>
    with
        RiverpodGameMixin,
        DuelSceneMixin,
        DuelCameraMixin,
        DuelInputMixin,
        DuelStatePlayback {
  Duel3DGame({required this.myController, this.enableCameraDebug = false})
    : slots = Field3DLayout.buildSlots(myController),
      super(
        world: World3D(),
        camera: CameraComponent3D(
          position: Field3DLayout.defaultCameraPosition.clone(),
          target: Field3DLayout.defaultCameraTarget.clone(),
          fovY: Field3DLayout.defaultFovY,
        ),
      );

  @override
  final int myController;

  @override
  final bool enableCameraDebug;

  @override
  final List<ZoneSlot3D> slots;

  /// 卡片菜单 overlay 名（页面注册 builder 时使用）。
  static const cardMenuOverlay = 'card_menu';

  @override
  String get cardMenuOverlayName => cardMenuOverlay;

  final List<ProviderSubscription> _playbackSubs = [];
  bool _playbackSubscribed = false;

  static Future<void>? _gpuBackendReady;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _attachPlaybackSubscriptions();
    await ensureGpuBackend();
    applyFraming(size);
    await assembleScene();
  }

  /// Game 层统一管理的状态订阅。
  void _attachPlaybackSubscriptions() {
    if (_playbackSubscribed) return;
    _playbackSubs.addAll([
      ref.listenManual<DuelFieldState>(duelFieldProvider, onFieldChanged),
      ref.listenManual(selectWindowProvider, (_, __) => _syncHighlights()),
      ref.listenManual(cardConfirmProvider, (_, __) => _syncHighlights()),
    ]);
    _playbackSubscribed = true;
    // B2：listenManual 不推存量——主动回放初始快照与高亮。
    onFieldChanged(null, ref.read(duelFieldProvider), animateAdded: false);
    _syncHighlights();
    if (isSceneReady) {
      _onSceneReady();
    } else {
      sceneReady.then((_) {
        if (!_playbackSubscribed) return;
        _onSceneReady();
      });
    }
  }

  void _syncHighlights() {
    syncHighlights(
      field: ref.read(duelFieldProvider),
      select: ref.read(selectWindowProvider),
      selectN: ref.read(selectWindowProvider.notifier),
      confirm: ref.read(cardConfirmProvider),
    );
  }

  void _onSceneReady() {
    onSceneReady(
      field: ref.read(duelFieldProvider),
      select: ref.read(selectWindowProvider),
      selectN: ref.read(selectWindowProvider.notifier),
      confirm: ref.read(cardConfirmProvider),
    );
  }

  /// 页面 dispose / Game 移除时解绑。
  void detachPlayback() {
    for (final sub in _playbackSubs) {
      sub.close();
    }
    _playbackSubs.clear();
    _playbackSubscribed = false;
    resetPlayback();
  }

  @override
  void onRemove() {
    detachPlayback();
    super.onRemove();
  }

  /// 供页面层等待：GpuBackend 就绪后再挂载 GameWidget。
  ///
  /// 失败后清空缓存允许重试。
  static Future<void> ensureGpuBackend() {
    final cached = _gpuBackendReady;
    if (cached != null) return cached;
    final future = GpuBackend.initialize();
    _gpuBackendReady = future;
    future.catchError((_) {
      _gpuBackendReady = null;
      return null;
    });
    return future;
  }

  @override
  Color backgroundColor() => CyberPalette.voidBlack;

  @override
  void update(double dt) {
    followCardMenu();
    super.update(dt);
    if (!isSceneReady) return;
    tickCamera(dt);
  }

  /// Flutter 热重载：先失效全局烘焙缓存，再让组件树重烘焙。
  @override
  void onHotReload() {
    CardTextureCache.instance.invalidateBaked();
    DigitAtlas.instance.invalidate();
    CardBadges.invalidate();
    super.onHotReload();
    unawaited(DigitAtlas.instance.ensureBaked());
    if (!isSceneReady) return;
    applyFraming(size);
  }
}
