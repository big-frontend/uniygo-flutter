import 'package:biz/duel/states/field_card.dart';
import 'package:cardlive/cardlive.dart';
import 'package:flame/game.dart';

import '../components/board_component.dart';
import '../components/center_timer_component.dart';
import '../components/phase_rail/phase_rail_component.dart';
import '../components/zone/zone_grid_component.dart';
import '../vfx/battle_presentation_component.dart';
import '../vfx/battle_presentation_component.dart';

/// 世界层组件装配：棋盘、卡槽、阶段轨道、中央计时与特效层。
mixin DuelFieldSceneMixin on FlameGame {
  /// 场上卡组件（未挂载为 null）。
  ZoneGridComponent? fieldCardsLayer;

  /// 阶段轨道组件（未挂载为 null）。
  PhaseRailComponent? phaseRailLayer;

  SummonQueueDriver? get summonDriver;

  /// 被动战斗表现组件：由 EffectMixin 的回放层显式推入状态。
  BattlePresentationComponent? battlePresentation;

  void Function(FieldCard? card, int? code)? get onCardSelectTyped;
  void Function(String zoneKey)? get onZoneInspect;
  void Function(String slotKey)? get onPlaceSlotTap;
  void Function()? get onPhaseLampTap;
  bool Function()? get isPhaseLampEnabled;
  void Function()? get onSurrenderTap;
  bool Function()? get isSurrenderEnabled;

  void emitAnchors();
  void applyImmersiveCamera();

  void initWorldComponents() {
    world.add(BoardComponent());
    final cards = ZoneGridComponent(
      onCardSelect: onCardSelectTyped,
      onZoneInspect: onZoneInspect,
      onPlaceSlotTap: onPlaceSlotTap,
    );
    fieldCardsLayer = cards;
    world.add(cards);
    cards.rebuild();
    initWorldVfx();
    final rail = PhaseRailComponent(
      onTap: onPhaseLampTap,
      enabledGetter: isPhaseLampEnabled,
      onSurrenderTap: onSurrenderTap,
      surrenderEnabledGetter: isSurrenderEnabled,
    );
    phaseRailLayer = rail;
    world.add(rail);
    world.add(CenterTimerComponent());
  }

  void initWorldVfx() {
    battlePresentation = BattlePresentationComponent();
    world.add(battlePresentation!);
    final driver = summonDriver;
    if (driver != null) world.add(driver);
  }

  void reloadWorld() {
    if (!world.isLoaded) return;
    for (final child in world.children.toList()) {
      child.removeFromParent();
    }
    fieldCardsLayer = null;
    phaseRailLayer = null;
    initWorldComponents();
  }
}
