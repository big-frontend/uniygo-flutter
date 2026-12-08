import 'package:flame/game.dart';

import '../components/hand_bar/hand_bar_component.dart';
import '../models/flame_field_snapshot.dart';

/// 状态快照应用与 HUD 可见性：widget 层推送快照，渲染层只做差分。
mixin DuelFieldSnapshotMixin on FlameGame {
  FlameFieldSnapshot snapshot = FlameFieldSnapshot.empty();

  HandBarComponent? get selfHandBar;
  HandBarComponent? get oppHandBar;

  void rebuildField();
  void refreshPhaseRail();
  void applyImmersiveCamera();
  void emitAnchors();

  bool _handBarsVisible = false;

  /// 手牌栏当前是否应可见（HandBarComponent.onLoad 读取）。
  bool get handBarsVisible => _handBarsVisible;

  void applySnapshot(FlameFieldSnapshot next) {
    final changed = next != snapshot;
    snapshot = next;
    if (world.isLoaded) {
      if (changed) rebuildField();
      refreshPhaseRail();
    }
    selfHandBar?.applySnapshot(next.selfHand);
    oppHandBar?.applySnapshot(next.oppHand);
    if (changed) emitAnchors();
  }

  void setFieldVisible(bool visible) {
    if (_handBarsVisible == visible) return;
  }

  void setHandBarsVisible(bool visible) {
    if (_handBarsVisible == visible) return;
    _handBarsVisible = visible;
    selfHandBar?.barVisible = visible;
    oppHandBar?.barVisible = visible;
    if (!hasLayout) return;
    applyImmersiveCamera();
    emitAnchors();
  }
}
