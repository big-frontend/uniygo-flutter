import 'package:biz/settings/ygo_settings_provider.dart';
import 'dart:async';
import 'dart:ui' show Color;

import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_attack_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/field/duel_shuffle_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/cyber_palette.dart';
import 'game/duel_camera_mixin.dart';
import 'game/duel_input_mixin.dart';
import 'game/duel_scene_mixin.dart';
import 'game/duel_3d_state_playback.dart';
import 'vfx/digit_atlas.dart';
import 'models/field_layout.dart';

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
  Duel3DGame({
    required this.myController,
    this.enableCameraDebug = false,
    this.screenHud = false,
    this.listenShuffle = true,
    this.listenConfirm = true,
  }) : slots = Field3DLayout.buildSlots(myController),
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
  final bool screenHud;

  /// 是否监听洗切状态；调试预览页自行播洗切动效，不需要监听。
  final bool listenShuffle;

  /// 是否监听确认层动效；调试预览页自行播确认动效，不需要监听。
  final bool listenConfirm;

  @override
  final List<ZoneSlot3D> slots;

  /// 卡片菜单 overlay 名（页面注册 builder 时使用）。
  static const cardMenuOverlay = 'card_menu';

  @override
  String get cardMenuOverlayName => cardMenuOverlay;

  final List<ProviderSubscription> _playbackSubs = [];
  bool _playbackSubscribed = false;

  /// 上一次推给播放层的快照：四个子 provider 分开订阅后，prev 得自己存。
  FieldSnapshot? _lastField;

  static Future<void>? _gpuBackendReady;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _attachPlaybackSubscriptions();
    await ensureGpuBackend();
    applyFraming(size);
    Field3DLayout.symmetricOpponent = ref
        .read(ygoSettingsProvider)
        .symmetricDuelLayout;
    await assembleScene();
  }

  /// 当前战场快照：四个子 provider 各取一份最新值组合。
  ///
  /// 聚合 provider 已禁用，播放层要的四份状态由这里组合成 [FieldSnapshot]。
  /// 同一次回调里只读一次，保证一份快照内部不会新旧混用。
  FieldSnapshot _readField() => (
    board: ref.read(duelBoardProvider),
    attack: ref.read(duelAttackProvider),
    hud: ref.read(duelStatusProvider),
    lp: ref.read(duelLpProvider),
    shuffle: ref.read(duelShuffleProvider),
    confirm: ref.read(cardConfirmProvider),
    chain: ref.read(duelChainProvider),
  );

  /// Game 层统一管理的状态订阅。
  ///
  /// 战场状态拆成四个子 provider 后分别订阅，任一子状态变化都推一次
  /// 「合成快照 + 与上一次的 diff」给播放层；等值变化直接跳过。
  void _attachPlaybackSubscriptions() {
    if (_playbackSubscribed) return;
    void onSubChanged() {
      final next = _readField();
      final prev = _lastField;
      if (prev == next) return;
      _lastField = next;
      onFieldChanged(prev, next);
    }

    _playbackSubs.addAll([
      ref.listenManual(duelBoardProvider, (_, _) => onSubChanged()),
      ref.listenManual(duelAttackProvider, (_, _) => onSubChanged()),
      ref.listenManual(duelStatusProvider, (_, _) => onSubChanged()),
      ref.listenManual(duelLpProvider, (_, _) => onSubChanged()),
      if (listenShuffle)
        ref.listenManual(duelShuffleProvider, (_, _) => onSubChanged()),
      ref.listenManual(duelChainProvider, (_, _) => onSubChanged()),
      ref.listenManual(selectProvider, (_, _) => _syncHighlights()),
      ref.listenManual(
        inlineSelectableHandSequencesProvider,
        (_, _) => _syncHighlights(),
      ),
      ref.listenManual(
        inlineSelectableFieldKeysProvider,
        (_, _) => _syncHighlights(),
      ),
      ref.listenManual(
        inlineSelectedHandSequencesProvider,
        (_, _) => _syncHighlights(),
      ),
      ref.listenManual(
        inlineSelectedFieldKeysProvider,
        (_, _) => _syncHighlights(),
      ),
      ref.listenManual(cardConfirmProvider, (prev, next) {
        if (listenConfirm && _confirmAffectsPlayback(prev, next)) {
          onSubChanged();
        }
        _syncHighlights();
      }),
      // 连锁栈变化也要重算 CL 角标：MSG_CHAIN_END 清空时没有选择题面，
      // 不补这一条的话角标会停在上一次连锁上（等下一次 MSG_SELECT_* 才消失）。
      ref.listenManual(duelChainProvider, (_, _) => _syncHighlights()),
    ]);
    _playbackSubscribed = true;
    // B2：listenManual 不推存量——主动回放初始快照与高亮。
    final initial = _readField();
    _lastField = initial;
    onFieldChanged(null, initial, animateAdded: false);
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
    // 高亮集合由 biz 的派生 provider 逐个取（与题面/场地同源），
    // 不在这里把几个派生值再合成一份聚合快照。
    syncHighlights(
      field: _readField(),
      select: ref.read(selectProvider),
      activatableZones: ref.read(activatableZoneKeysProvider),
      placeTargetFieldKeys: ref.read(placeTargetFieldKeysProvider),
      selectableFieldKeys: ref.read(inlineSelectableFieldKeysProvider),
      selectedFieldKeys: ref.read(inlineSelectedFieldKeysProvider),
      selectableHandSequences: ref.read(inlineSelectableHandSequencesProvider),
      selectedHandSequences: ref.read(inlineSelectedHandSequencesProvider),
      confirm: ref.read(cardConfirmProvider),
    );
  }

  bool _confirmAffectsPlayback(CardConfirmState? prev, CardConfirmState next) {
    if (prev == null) return true;
    return prev.deckTops != next.deckTops ||
        prev.deckTopRevealTick != next.deckTopRevealTick ||
        prev.reverseDeckTick != next.reverseDeckTick ||
        prev.revealedDeckPlayer != next.revealedDeckPlayer ||
        prev.revealedDeckCards != next.revealedDeckCards;
  }

  void _onSceneReady() {
    onSceneReady(
      field: _readField(),
      select: ref.read(selectProvider),
      activatableZones: ref.read(activatableZoneKeysProvider),
      placeTargetFieldKeys: ref.read(placeTargetFieldKeysProvider),
      selectableFieldKeys: ref.read(inlineSelectableFieldKeysProvider),
      selectedFieldKeys: ref.read(inlineSelectedFieldKeysProvider),
      selectableHandSequences: ref.read(inlineSelectableHandSequencesProvider),
      selectedHandSequences: ref.read(inlineSelectedHandSequencesProvider),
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
    _lastField = null;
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
  Color backgroundColor() =>
      screenHud ? const Color(0x00000000) : CyberPalette.voidBlack;

  @override
  void update(double dt) {
    if (screenHud && isSceneReady) {
      handFanSelf.scale.setValues(0, 0, 0);
      handFanOpp.scale.setValues(0, 0, 0);
    }
    followCardMenu();
    super.update(dt);
    if (!isSceneReady) return;
    final symmetric = ref.read(ygoSettingsProvider).symmetricDuelLayout;
    if (Field3DLayout.symmetricOpponent != symmetric) {
      Field3DLayout.symmetricOpponent = symmetric;
      zoneGrid.refreshOpponentOrientation();
    }
    tickCamera(dt);
    advanceDeals(dt);
    if (tickChainDeparted(dt)) _syncHighlights();
    // 名牌 billboard：远端那块躺着看几乎是侧边，文字读不出来。
    // 每帧跟相机（环视/运镜时也要跟着转）。
    if (!screenHud) {
      selfPlate.faceCamera(camera);
      oppPlate.faceCamera(camera);
    }
  }

  /// Flutter 热重载：先失效全局烘焙缓存，再让组件树重烘焙。
  @override
  void onHotReload() {
    DigitAtlas.instance.invalidate();
    super.onHotReload();
    unawaited(DigitAtlas.instance.ensureBaked());
    if (!isSceneReady) return;
    applyFraming(size);
  }
}
