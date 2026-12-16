import 'dart:ui' as ui;

import 'package:biz/card_image_loader.dart';
import 'package:cardlive/cardlive.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/duel/states/playmat_anchor_data.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import 'components/hand_fan/hand_fan_component.dart';
import 'components/lp/lp_component.dart';

import 'components/phase_rail/phase_rail_component.dart';
import 'components/player_status/player_status_card_component.dart';
import 'components/zone/zone_grid_component.dart';
import 'models/flame_field_snapshot.dart';
import 'util/camera_viewport_layout.dart';
import 'game/duel_field_anchor_mixin.dart';
import 'game/duel_field_camera_mixin.dart';
import 'game/duel_field_effect_mixin.dart';
import 'game/duel_field_query_mixin.dart';
import 'game/duel_field_scene_mixin.dart';
import 'game/duel_field_snapshot_mixin.dart';
import 'package:duel_room1/field/components/phase_rail/phase_rail_layout.dart';
import 'package:duel_room1/layout/duel_room_layout.dart';

export 'util/duel_field_layout.dart';

/// 决斗场地 FlameGame：相机、世界组件、快照与 Flutter 锚点。
class DuelFieldGame extends FlameGame
    with
        ScaleDetector,
        ScrollDetector,
        DuelFieldCameraMixin,
        DuelFieldSceneMixin,
        DuelFieldSnapshotMixin,
        DuelFieldQueryMixin,
        DuelFieldEffectMixin,
        DuelFieldAnchorMixin {
  static const double _boardContentHeight = 510.0;
  static const double _horizontalReserved = 24.0;
  static const double _topReserved = 96.0;
  static const double _bottomReserved = 96.0;

  @override
  double get boardContentWidth => PhaseRailLayout.boardContentWidth;

  @override
  double get boardContentHeight => _boardContentHeight;

  @override
  double get horizontalReserved => _horizontalReserved;

  DuelRoomLayoutSpec? _layoutSpec;

  @override
  EdgeInsets get viewPadding => _layoutSpec?.safePadding ?? EdgeInsets.zero;

  Rect get safeRect => CameraViewportLayout.resolve(
    Size(size.x, size.y),
    safePadding: viewPadding,
  ).safeRect;

  final Function(FieldCard? card, int? code)? onCardSelect;
  final void Function(String zoneKey)? onZoneInspect;
  final VoidCallback? onPhaseLampTap;
  final bool Function()? isPhaseLampEnabled;
  final VoidCallback? onSurrenderTap;
  final bool Function()? isSurrenderEnabled;
  final void Function(String slotKey)? onPlaceSlotTap;
  final void Function(int index, int code)? onHandCardTap;
  final void Function(int index, int code)? onHandCardSecondaryTap;
  final void Function(FieldCard card, int code)? onFieldCardSecondaryTap;
  final bool contextMenuEnabled;
  final ValueChanged<PlaymatAnchorData>? onAnchorsChanged;

  HandFanComponent? handFanSelf;
  HandFanComponent? handFanOpp;

  LpComponent? selfLpComponent;
  LpComponent? oppoLpComponent;
  int _lastLpChangeTick = 0;

  String? anchorSignature;

  DuelFieldGame({
    this.onCardSelect,
    this.onZoneInspect,
    this.onPhaseLampTap,
    this.isPhaseLampEnabled,
    this.onSurrenderTap,
    this.isSurrenderEnabled,
    this.onPlaceSlotTap,
    this.onHandCardTap,
    this.onHandCardSecondaryTap,
    this.onFieldCardSecondaryTap,
    this.contextMenuEnabled = false,
    this.onAnchorsChanged,
  });

  @override
  Color backgroundColor() => Colors.transparent;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    handFanOpp = HandFanComponent(isSelfSide: false);
    handFanSelf = HandFanComponent(
      isSelfSide: true,
      onCardTap: onHandCardTap,
      onCardSecondaryTap: onHandCardSecondaryTap,
      contextMenuEnabled: contextMenuEnabled,
    );
    selfLpComponent = LpComponent(anchor: Vector2.zero());
    oppoLpComponent = LpComponent(anchor: Vector2.zero());
    camera.viewport.addAll([handFanOpp!, handFanSelf!]);
    camera.viewport.addAll([
      PlayerStatusCardComponent(isSelf: false),
      PlayerStatusCardComponent(isSelf: true),
      selfLpComponent!,
      oppoLpComponent!,
    ]);
    relayoutHandBars();
    handFanSelf!.barVisible = handBarsVisible;
    handFanOpp!.barVisible = handBarsVisible;
    handFanSelf!.applySnapshot(snapshot.selfHand);
    handFanOpp!.applySnapshot(snapshot.oppHand);
    initWorldComponents();
    primeVfxState(snapshot);
    applyImmersiveCamera();
    emitAnchors();
  }

  @override
  void applySnapshot(FlameFieldSnapshot next) {
    super.applySnapshot(next);
    final tick = next.lpChangeTick;
    if (tick < _lastLpChangeTick) {
      // 新对局（tick 归零回退）：清空未播完的 toast。
      selfLpComponent?.reset();
      oppoLpComponent?.reset();
    } else if (tick > _lastLpChangeTick) {
      final event = next.lpChangeEvent;
      if (event != null) {
        final isSelf = event.player == next.myController;
        (isSelf ? selfLpComponent : oppoLpComponent)?.show(event);
      }
    }
    _lastLpChangeTick = tick;
    syncVfxSnapshot(next);
  }

  /// 按视口/手牌栏位置计算双方 LP toast 锚点，并同步视觉倍率。
  ///
  /// 我方 toast 在手牌栏正上方、对方在手牌栏正下方，双方关于屏幕
  /// 水平中线严格镜像；锚点由外部托管的两个单侧 LpComponent 持有。
  void syncLpComponents() {
    final self = selfLpComponent;
    final oppo = oppoLpComponent;
    if (self == null || oppo == null || size.x <= 0 || size.y <= 0) return;
    final halfH = LpComponent.toastHeight / 2;
    final centerX = size.x / 2;
    final ySelf =
        size.y -
        viewPadding.bottom -
        HandFanComponent.barHeight -
        HandFanComponent.bottomPadding -
        LpComponent.gap -
        halfH;
    final yOpp =
        viewPadding.bottom +
        HandFanComponent.barHeight +
        HandFanComponent.bottomPadding +
        LpComponent.gap +
        halfH;
    self.setAnchor(Vector2(centerX, ySelf));
    oppo.setAnchor(Vector2(centerX, yOpp));
    final zoom = camera.viewfinder.zoom.clamp(0.85, 1.3).toDouble();
    self.zoom = zoom;
    oppo.zoom = zoom;
  }

  void setLayoutSpec(DuelRoomLayoutSpec spec) {
    if (_layoutSpec == spec) return;
    _layoutSpec = spec;
    if (!hasLayout) return;
    applyImmersiveCamera();
    relayoutHandBars();
    emitAnchors();
  }

  @override
  void relayoutHandBars() {
    if (size.x <= 0 || size.y <= 0) return;
    final safe = safeRect;
    handFanSelf?.layoutFor(viewportSize: size, safeRect: safe);
    handFanOpp?.layoutFor(viewportSize: size, safeRect: safe);
  }

  @override
  ZoneGridComponent? get fieldCardsLayer => _fieldCards;
  ZoneGridComponent? _fieldCards;
  @override
  set fieldCardsLayer(ZoneGridComponent? value) => _fieldCards = value;

  @override
  PhaseRailComponent? get phaseRailLayer => _phaseRail;
  PhaseRailComponent? _phaseRail;
  @override
  set phaseRailLayer(PhaseRailComponent? value) => _phaseRail = value;

  @override
  SummonQueueDriver? get summonDriver => _summonDriver;
  final SummonQueueDriver _summonDriver = SummonQueueDriver(priority: 25);

  @override
  void Function(FieldCard?, int?)? get onCardSelectTyped => onCardSelect;

  ZoneGridComponent? get fieldCards => _fieldCards;

  PhaseRailComponent? get phaseRailComponent => _phaseRail;

  void rebuildField() => _fieldCards?.rebuild();

  void refreshPhaseRail() => _phaseRail?.notifyStateChanged();

  ui.Image? getCachedCardImage(int code) => CardImageLoader.I.get(code);

  Future<ui.Image?> loadCardImage(int code) =>
      CardImageLoader.I.load(code, targetWidth: _fieldCardDecodeWidth);

  static const int _fieldCardDecodeWidth = 256;

  Rect? selectedHandCardRect() => handFanSelf?.selectedCardRect();

  @override
  void onHotReload() {
    super.onHotReload();
    reloadWorld();
    primeVfxState(snapshot);
    anchorSignature = null;
    emitAnchors();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    applyImmersiveCamera();
    relayoutHandBars();
    if (isLoaded) emitAnchors();
  }
}

EdgeInsets cameraHudInsetsFor({required bool hudVisible}) {
  if (!hudVisible) return EdgeInsets.zero;
  return EdgeInsets.only(
    top: DuelFieldGame._topReserved,
    bottom: DuelFieldGame._bottomReserved,
  );
}
