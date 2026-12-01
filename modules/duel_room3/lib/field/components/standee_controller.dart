import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';

import 'card_standee.dart';
import '../models/field_layout.dart';
import '../models/standee_state.dart';
import '../util/raycast_3d.dart';
import '../util/standee_diff.dart';

/// 立牌控制器：按快照 diff 维护场上立牌的生命周期与摆放。
///
/// - 新增：在槽位生成并播登场动画（默认 scale-in；召唤演出由
///   EffectsManager 另行触发后再调 playEntrance）
/// - 更新：表示形式/素材/卡号变化原地补间
/// - 移除：播破坏动画后回收
class StandeeController extends Component3D {
  StandeeController({
    required List<ZoneSlot3D> slots,
    required this.myController,
  }) : slotByKey = {
         for (final slot in slots)
           for (final key in slot.slotKeys) key: slot,
       },
       slotByLabel = {for (final slot in slots) slot.label: slot};

  /// 己方 controller（0/1）。离场落点要按「卡属于哪一侧」选己方/对方
  /// 的墓地、卡组、额外槽位——EMZ 这类双方共用的槽位上 `slot.side`
  /// 不可靠，必须看卡槽 key 的 controller 前缀。
  final int myController;

  /// 卡槽 key（controller_zone_sequence）→ 槽位。EMZ 双方 key 都有映射。
  final Map<String, ZoneSlot3D> slotByKey;

  /// 卡槽 label → 槽位。侧区（墓地/卡组/额外）`slotKeys` 为空，
  /// 只有 label 能查到它们，离场落点靠这张表。
  final Map<String, ZoneSlot3D> slotByLabel;

  final Map<String, CardStandee> _byKey = {};
  Map<String, StandeeCardView> _snapshot = {};

  /// 离场落地回调（世界坐标，y=0 地砖面）。
  ///
  /// 由 [Duel3DGame] 注入：送墓补「清白闪亮」、回卡组补「卡组顶下压」。
  /// 控制器自己不认识 EffectsManager（组件层不该反向依赖特效层）。
  void Function(StandeeExit exit, Vector3 ground)? onExitLanded;

  CardStandee? at(String zoneKey) => _byKey[zoneKey];

  /// 卡槽的世界坐标（立牌中心）。未知 key 返回 null。
  Vector3? slotStandeeCenter(String zoneKey) {
    final slot = slotByKey[zoneKey];
    return slot == null ? null : Field3DLayout.standeeCenter(slot);
  }

  /// 卡槽地砖中心（y=0，效果落点用）。未知 key 返回 null。
  Vector3? slotGroundCenter(String zoneKey) {
    return slotByKey[zoneKey]?.center;
  }

  /// 应用新快照：diff 后增删改。
  ///
  /// [exits] 是「本次消失的卡槽 → 离场去向」（设计稿 `03 动效时间轴`
  /// 第 02/04/05 行）。给了去向就播对应的飞牌轨迹；没给（或槽位查不到）
  /// 退回原来的原地倒地——例如被除外、被解放、被弹回手牌，这些设计稿
  /// 没有专门轨迹。
  void applySnapshot(
    Map<String, StandeeCardView> next, {
    bool animateAdded = true,
    Map<String, StandeeExit> exits = const {},
  }) {
    final diff = diffStandeeCards(_snapshot, next);
    if (diff.isEmpty) return;
    _snapshot = Map.of(next);

    for (final key in diff.removed.keys) {
      final standee = _byKey.remove(key);
      if (standee == null) continue;
      if (standee.dying) {
        standee.removeFromParent();
        continue;
      }
      final exit = exits[key];
      final target = exit == null ? null : _exitTarget(key, exit);
      if (exit == null || target == null) {
        standee.die(onDone: standee.removeFromParent);
        continue;
      }
      standee.playExit(
        exit,
        target,
        onDone: () {
          // 落地特效先于回收：送墓的白环要落在墓地槽位地面上。
          onExitLanded?.call(exit, Vector3(target.x, 0, target.z));
          standee.removeFromParent();
        },
      );
    }
    for (final entry in diff.added.entries) {
      _spawn(entry.key, entry.value, animate: animateAdded);
    }
    for (final entry in diff.updated.entries) {
      _byKey[entry.key]?.applyCard(
        code: entry.value.code,
        position: entry.value.position,
        overlayCount: entry.value.overlayCount,
      );
    }
  }

  /// 离场落点：按卡槽 key 的 controller 前缀选己方/对方的墓地、卡组、
  /// 额外槽位（世界坐标，立牌中心高度）。
  Vector3? _exitTarget(String zoneKey, StandeeExit exit) {
    final prefix = zoneKey.startsWith('${myController}_') ? 'self' : 'opp';
    final label = switch (exit) {
      StandeeExit.grave => '${prefix}_grave',
      StandeeExit.deck => '${prefix}_deck',
      StandeeExit.extra => '${prefix}_extra',
    };
    final slot = slotByLabel[label];
    return slot == null ? null : Field3DLayout.standeeCenter(slot);
  }

  /// 直接清场（新对局/离房）。
  void clearAll() {
    _snapshot.clear();
    for (final standee in _byKey.values) {
      standee.removeFromParent();
    }
    _byKey.clear();
  }

  void _spawn(String key, StandeeCardView view, {bool animate = true}) {
    final slot = slotByKey[key];
    if (slot == null) return; // 手牌/额外等区域不立牌
    final standee = CardStandee(
      slotId: slot.id,
      code: view.code,
      cardPosition: view.position,
      role: slot.role,
      overlayCount: view.overlayCount,
    );
    standee.position.setFrom(Field3DLayout.standeeCenter(slot));
    _byKey[key] = standee;
    add(standee);
    if (animate) standee.playEntrance(StandeeEntrance.appear);
  }

  /// 射线拾取：命中最近立牌的卡槽 key，未命中返回 null。
  String? hitTest(Ray3D ray) {
    String? bestKey;
    var bestT = double.infinity;
    for (final entry in _byKey.entries) {
      if (entry.value.dying) continue;
      final t = intersectAabb(ray, entry.value.hitAabb());
      if (t != null && t < bestT) {
        bestT = t;
        bestKey = entry.key;
      }
    }
    return bestKey;
  }
}
