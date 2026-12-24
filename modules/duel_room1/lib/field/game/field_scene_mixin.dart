import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import 'package:biz/duel/states/field_card.dart';
import 'package:cardlive/cardlive.dart';

import '../components/board/board_component.dart';
import '../components/center_timer_component.dart';
import '../components/hand_fan/hand_fan_component.dart';
import '../components/hand_fan/hand_fan_layout.dart';
import '../components/lp/lp_component.dart';
import '../components/phase_rail/phase_rail_component.dart';
import '../components/player_status/player_status_card_component.dart';
import '../components/zone/zone_grid_component.dart';
import '../components/player_status/player_status_layout.dart';
import 'package:duel_room1/duel_room_layout.dart';
import '../util/duel_field_layout.dart';
import '../vfx/battle_presentation_component.dart';
import '../vfx/field_feedback_component.dart';
import '../vfx/field_relation_overlay.dart';

/// 场地/HUD 组件装配与可见性（参照 r3 DuelSceneMixin 收敛场景装配）。
///
/// 游戏实例（[DuelFieldGame]）提供交互回调、几何与状态输入；
/// 本 mixin 负责创建并挂载全部 Flame 组件、维护场景就绪标记，
/// 以及手牌栏/LP toast 的布局同步。
mixin FieldSceneMixin on FlameGame {
  // ── 宿主 game 提供的回调与状态输入 ──
  void Function(FieldCard? card, int? code)? get onCardSelect;
  void Function(String zoneKey)? get onZoneInspect;
  void Function(String slotKey)? get onPlaceSlotTap;
  void Function(int index, int code)? get onHandCardTap;
  void Function(int index, int code)? get onHandCardSecondaryTap;
  void Function(int index, int code)? get onHandCardLongPress;
  bool get contextMenuEnabled;
  VoidCallback? get onPhaseLampTap;
  bool Function()? get isPhaseLampEnabled;
  VoidCallback? get onSurrenderTap;
  bool Function()? get isSurrenderEnabled;

  /// 把当前手牌显示状态推给刚装配的双方手牌组件（由 game 实现）。
  void syncHandFans();
  Rect get safeRect;
  Offset worldToWidget(Vector2 point);
  EdgeInsets get viewPadding;
  DuelRoomLayoutSpec get activeLayout;

  // ── 由其他 mixin 提供的动作 ──
  void applyImmersiveCamera();
  void emitAnchors();
  void primeVfxState();

  // ── 场景组件（装配后由各 mixin / game 共享）──
  late HandFanComponent handFanSelfComponent;
  late HandFanComponent handFanOppComponent;
  late ZoneGridComponent fieldCardsComponent;
  late PhaseRailComponent phaseRailComponent;
  late BattlePresentationComponent battlePresentationComponent;
  late FieldFeedbackComponent fieldFeedbackComponent;
  late FieldRelationOverlay fieldRelationOverlay;
  late PlayerStatusCardComponent selfStatusComponent;
  late PlayerStatusCardComponent oppStatusComponent;
  late LpComponent selfLpComponent;
  late LpComponent oppoLpComponent;
  SummonQueueDriver summonDriver = SummonQueueDriver(priority: 25);

  bool _sceneReady = false;

  /// 场地组件是否已装配（[assembleScene] 已完成）。
  bool get isSceneReady => _sceneReady;

  bool _handBarsVisible = false;

  /// 手牌栏当前是否应可见（由外部写入两个 HandFanComponent）。
  bool get handBarsVisible => _handBarsVisible;

  /// 装配全部 2D 场地组件：手牌栏、场上卡槽、战斗表现、LP 组件与 HUD。
  /// 在 onLoad 与热重载时调用（与原 DuelFieldGame.assembleScene 顺序一致）。
  void assembleScene() {
    handFanOppComponent = HandFanComponent(isSelfSide: false);
    handFanSelfComponent = HandFanComponent(
      isSelfSide: true,
      contextMenuEnabled: contextMenuEnabled,
    );
    handFanSelfComponent.onCardTap = (index, code) {
      onHandCardTap?.call(index, code);
    };
    handFanSelfComponent.onCardSecondaryTap = (index, code) {
      onHandCardSecondaryTap?.call(index, code);
    };
    handFanSelfComponent.onCardLongPress = (index, code) {
      onHandCardLongPress?.call(index, code);
    };
    selfLpComponent = LpComponent(anchor: Vector2.zero());
    oppoLpComponent = LpComponent(anchor: Vector2.zero());
    oppStatusComponent = PlayerStatusCardComponent(isSelf: false);
    selfStatusComponent = PlayerStatusCardComponent(isSelf: true);
    fieldFeedbackComponent = FieldFeedbackComponent();
    camera.viewport.addAll([handFanOppComponent, handFanSelfComponent]);
    camera.viewport.addAll([
      oppStatusComponent,
      selfStatusComponent,
      selfLpComponent,
      oppoLpComponent,
      fieldFeedbackComponent,
    ]);
    fieldCardsComponent = ZoneGridComponent();
    _sceneReady = true;
    relayoutHandBars();
    handFanSelfComponent.barVisible = handBarsVisible;
    handFanOppComponent.barVisible = handBarsVisible;
    syncHandFans();
    world.add(BoardComponent());
    fieldCardsComponent.onCardSelect = (card, code) {
      onCardSelect?.call(card, code);
    };
    fieldCardsComponent.onZoneInspect = (zoneKey) {
      onZoneInspect?.call(zoneKey);
    };
    fieldCardsComponent.onPlaceSlotTap = (slotKey) {
      onPlaceSlotTap?.call(slotKey);
    };
    world.add(fieldCardsComponent);
    fieldCardsComponent.rebuild();
    fieldCardsComponent.layoutColumns(activeLayout.columnStretch);
    battlePresentationComponent = BattlePresentationComponent();
    world.add(battlePresentationComponent);
    fieldRelationOverlay = FieldRelationOverlay();
    world.add(fieldRelationOverlay);
    world.add(summonDriver);
    phaseRailComponent = PhaseRailComponent();
    phaseRailComponent.onTap = () {
      onPhaseLampTap?.call();
    };
    phaseRailComponent.enabledGetter = () =>
        isPhaseLampEnabled?.call() ?? false;
    phaseRailComponent.onSurrenderTap = () {
      onSurrenderTap?.call();
    };
    phaseRailComponent.surrenderEnabledGetter = () =>
        isSurrenderEnabled?.call() ?? false;
    world.add(phaseRailComponent);
    world.add(CenterTimerComponent());
    primeVfxState();
    applyImmersiveCamera();
    emitAnchors();
  }

  void setFieldVisible(bool visible) {
    if (_handBarsVisible == visible) return;
  }

  void setHandBarsVisible(bool visible) {
    if (_handBarsVisible == visible) return;
    _handBarsVisible = visible;
    // 页面在 GameWidget 挂载前就会调用本方法设置初始可见性；此时场景尚未
    // 装配完成，late 组件还未初始化。只记录状态，等 assembleScene() 应用。
    if (!_sceneReady) return;
    handFanSelfComponent.barVisible = visible;
    handFanOppComponent.barVisible = visible;
    if (!hasLayout) return;
    applyImmersiveCamera();
    emitAnchors();
  }

  /// 按视口/安全区重新布局双方手牌栏（手牌与名牌共用布局规格的局部缩放）。
  void relayoutHandBars() {
    if (!_sceneReady || size.x <= 0 || size.y <= 0) return;
    final safe = safeRect;
    final spec = activeLayout;
    fieldCardsComponent.layoutColumns(spec.columnStretch);
    void layoutSide(PlayerStatusCardComponent status, HandFanComponent hand) {
      final self = status.isSelf;
      final slot = DuelFieldLayout.extraSlotPos(isSelf: self);
      final edge = Vector2(
        slot.dx * spec.columnStretch + (self ? -.5 : .5) * DuelFieldLayout.slotWidth,
        self ? DuelFieldLayout.boardRect.bottom : DuelFieldLayout.boardRect.top,
      );
      final rect = PlayerStatusLayout.screenRect(
        isSelf: self,
        safeRect: safe,
        extraEdge: worldToWidget(edge),
        scale: spec.statusScale,
        gap: 8.0 * spec.scale,
      );
      status.layoutFor(rect);
      hand.layoutFor(
        viewportSize: size,
        safeRect: safe,
        handScale: spec.handScale,
      );
    }

    layoutSide(selfStatusComponent, handFanSelfComponent);
    layoutSide(oppStatusComponent, handFanOppComponent);
  }

  /// 按视口/手牌栏位置计算双方 LP toast 锚点，并同步视觉倍率。
  ///
  /// 我方 toast 在手牌栏正上方、对方在手牌栏正下方，双方关于屏幕
  /// 水平中线严格镜像；锚点由两个单侧 LpComponent 持有。
  void syncLpComponents() {
    if (!_sceneReady) return;
    final self = selfLpComponent;
    final oppo = oppoLpComponent;
    if (size.x <= 0 || size.y <= 0) return;
    // LP toast 为屏幕空间组件：桌面 1080 下倍率 1.32，随屏高等比缩放。
    final zoom = activeLayout.uiScale;
    final handScale = activeLayout.handScale;
    // toast 视觉半高（含弹入 easeOutBack 的过冲余量）+ 间隙：锚点必须在
    // 手牌「上浮 + 放大 + 凸弧」后的最高沿之上，否则抬起的手牌会盖住它。
    final scale = activeLayout.scale;
    final toastGap = LpComponent.gap * scale;
    final halfH = LpComponent.toastHeight / 2 * zoom + toastGap;
    final centerX = size.x / 2;
    final geometry = HandBarViewportGeometry.resolve(
      viewport: Size(size.x, size.y),
      safeRect: safeRect,
    );
    final selfBaseY = HandFanComponent.baseLineYFor(
      isSelfSide: true,
      viewportHeight: size.y,
      edgeInset: geometry.edgeInset,
      scale: handScale,
    );
    final oppBaseY = HandFanComponent.baseLineYFor(
      isSelfSide: false,
      viewportHeight: size.y,
      edgeInset: safeRect.top,
      scale: handScale,
    );
    final halfScaledCard =
        HandFanLayout.cardHeight *
        handScale *
        HandFanLayout.activeScale /
        2;
    // 我方手牌向上抬起（凸弧 + activeLift + 放大）；取中心张最高沿。
    final selfTop =
        selfBaseY -
        (HandFanLayout.arcLift + HandFanLayout.activeLift) * handScale -
        halfScaledCard;
    // 对方手牌是关于屏幕中线镜像的：凸弧/上浮朝下，取最低沿。
    final oppBottom =
        oppBaseY +
        (HandFanLayout.arcLift + HandFanLayout.activeLift) * handScale +
        halfScaledCard;
    final ySelf = selfTop - toastGap - halfH;
    final yOpp = oppBottom + toastGap + halfH;
    self.setAnchor(Vector2(centerX, ySelf));
    oppo.setAnchor(Vector2(centerX, yOpp));
    self.zoom = zoom;
    oppo.zoom = zoom;
  }

  /// 当前选中手牌的屏幕矩形（操作菜单锚定用）。
  Rect? selectedHandCardRect() =>
      _sceneReady ? handFanSelfComponent.selectedCardRect() : null;

  /// 第 [index] 张手牌的屏幕矩形：菜单直接按 selectedSequence 查询，
  /// 不依赖游戏侧上一帧同步到的选中下标。
  Rect? handCardRect(int index) =>
      _sceneReady ? handFanSelfComponent.cardRect(index) : null;
}
