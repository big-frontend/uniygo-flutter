import 'package:flame/game.dart';

import '../components/hand_fan/hand_fan_component.dart';
import '../models/flame_field_snapshot.dart';

/// 状态快照应用与 HUD 可见性：widget 层推送快照，渲染层只做差分。
mixin DuelFieldSnapshotMixin on FlameGame {
  FlameFieldSnapshot snapshot = FlameFieldSnapshot.empty();

  HandFanComponent? get handFanSelf;
  HandFanComponent? get handFanOpp;

  void rebuildField();
  void refreshPhaseRail();
  void applyImmersiveCamera();
  void emitAnchors();

  bool _handBarsVisible = false;

  /// 手牌栏当前是否应可见（由外部写入两个 HandFanComponent）。
  bool get handBarsVisible => _handBarsVisible;

  void applySnapshot(FlameFieldSnapshot next) {
    final changed = next != snapshot;
    snapshot = next;
    if (world.isLoaded) {
      if (changed) rebuildField();
      refreshPhaseRail();
    }
    handFanSelf?.applySnapshot(next.selfHand);
    handFanOpp?.applySnapshot(next.oppHand);
    if (changed) emitAnchors();
  }

  void setFieldVisible(bool visible) {
    if (_handBarsVisible == visible) return;
  }

  void setHandBarsVisible(bool visible) {
    if (_handBarsVisible == visible) return;
    _handBarsVisible = visible;
    handFanSelf?.barVisible = visible;
    handFanOpp?.barVisible = visible;
    if (!hasLayout) return;
    applyImmersiveCamera();
    emitAnchors();
  }
}
