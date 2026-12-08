import 'dart:ui' as ui;

import 'package:biz/card_image_loader.dart';
import 'package:cardlive/cardlive.dart';
import 'package:biz/duel/models/field_card.dart';
import 'package:biz/duel/models/playmat_anchor_data.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import 'components/hand_bar/hand_bar_component.dart';

import 'components/phase_rail/phase_rail_component.dart';
import 'components/player_status/player_status_card_component.dart';
import 'components/zone/zone_grid_component.dart';
import 'fx/lp_change_toast_component.dart';
import 'fx/summon_effect_adapter.dart';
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

  HandBarComponent? selfHandBar;
  HandBarComponent? oppHandBar;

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
    oppHandBar = HandBarComponent(isSelfSide: false);
    selfHandBar = HandBarComponent(
      isSelfSide: true,
      onCardTap: onHandCardTap,
      onCardSecondaryTap: onHandCardSecondaryTap,
    );
    camera.viewport.addAll([oppHandBar!, selfHandBar!]);
    camera.viewport.addAll([
      PlayerStatusCardComponent(isSelf: false),
      PlayerStatusCardComponent(isSelf: true),
      LpChangeToastComponent(isSelf: false),
      LpChangeToastComponent(isSelf: true),
    ]);
    initWorldComponents();
    applyImmersiveCamera();
    emitAnchors();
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
    selfHandBar?.relayout();
    oppHandBar?.relayout();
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
  SummonEffectAdapter? get summonAdapter => _summonAdapter;
  late final SummonEffectAdapter _summonAdapter = SummonEffectAdapter(
    _summonDriver,
  );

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

  Rect? selectedHandCardRect() => selfHandBar?.selectedCardRect();

  @override
  void onHotReload() {
    super.onHotReload();
    reloadWorld();
    anchorSignature = null;
    emitAnchors();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    applyImmersiveCamera();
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
