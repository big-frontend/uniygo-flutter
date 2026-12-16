import 'dart:async';
import 'dart:ui' as ui;

import 'package:biz/duel/states/field_card.dart';
import 'package:biz/util/field_zone_key.dart' show parseZoneKey;
import 'package:duelink/duelink.dart'
    show CARD_ZONE_DECK, CARD_ZONE_EXTRA, CARD_ZONE_GRAVE, CARD_ZONE_REMOVED;
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../../models/field_layout.dart';
import '../../util/raycast_3d.dart';
import '../../util/tween_3d.dart';
import '../../vfx/vfx_runtime.dart';
import '../../vfx/ring_mesh.dart';
import '../card/card_component.dart';
import '../card/card_diff.dart';
import '../card/card_motion.dart';
import '../card/card_state.dart';
import '../pile/pile_component.dart';
import '../slot/slot_component.dart';
import 'zone_paint.dart';

/// 场地区域组件：**整块地板 + 32 个卡槽 + 场上卡层**都在这里。
/// 卡片本体（[CardComponent]）只管画成什么样。
/// 主卡组/额外卡组/墓地/除外四类牌堆的自身绘制与顶牌翻转归 [PileComponent]；
/// 跨区飞牌、回卡组/送墓/除外等联动动效仍由本组件编排。
///
/// 槽位部分：
/// - 地板：深蓝渐变底 + 列分隔 + 行色带 + 前亮后暗外框；
/// - 为每个槽位实例化一个 [SlotComponent]（填充 + 边框 + 短码）；
///   同 role 的槽位共用同一张填充底纹，短码由 [SlotComponent] 自己烘焙；
/// - 槽位高亮（选择/放置）与静态纹理热重载。
///
/// 场上卡部分：
/// - 摆放：卡槽 → 世界坐标 / yaw（守备横置 + 对方 180° 点对称）
/// - 生命周期：快照 diff → 生成 / 更新 / 离场演出 / 回收
/// - 动画：登场、送墓抛物线、回卡组收束、攻击前扑、受击滑退、破坏
/// - 交互：射线拾取（命中判定在 [CardComponent] 内）、槽位坐标查询
/// - UI 状态：可选择描边、连锁角标、红点提醒
///
/// 槽位高亮脉冲与暗角系数在 [SlotComponent] 内部维护，本组件只做转发。
/// 静态地板/卡位贴图烘焙在 [zone_paint.dart]，单卡运动状态在 [CardMotion]；
/// 本组件只保留场景装配、快照编排与对外 API，避免再拆出第二个场上组件。
class ZoneGridComponent extends Component3D {
  ZoneGridComponent({required this.slots, this.myController = 0, this.runtime})
    : _slotByKey = {
        for (final slot in slots)
          for (final key in slot.slotKeys) key: slot,
      },
      _slotByLabel = {for (final slot in slots) slot.label: slot} {
    for (final slot in slots) {
      if (!isPileSlot(slot)) continue;
      final pile = PileComponent(
        slot: slot,
        myController: myController,
        runtime: runtime,
      );
      _pilesByLabel[slot.label] = pile;
      for (final key in slot.slotKeys) {
        _pilesByKey[key] = pile;
      }
      add(pile);
    }
  }

  /// 主卡组 / 额外卡组 / 墓地 / 除外是「牌堆」，由 [PileComponent] 负责自身表现。
  static bool isPileSlot(ZoneSlot3D slot) => switch (slot.role) {
    ZoneRole.deck ||
    ZoneRole.extra ||
    ZoneRole.grave ||
    ZoneRole.banish => true,
    _ => false,
  };

  bool _isFieldCardKey(String key) {
    final slot = _slotByKey[key];
    return slot != null && !isPileSlot(slot);
  }

  final List<ZoneSlot3D> slots;

  /// 区域 key（controller_zone_sequence）→ 槽位；EMZ 携带双方两个 key。
  /// setSlotHighlight 先翻译成 slot.id，否则对方侧 EMZ key 的高亮静默不亮。
  final Map<String, ZoneSlot3D> _slotByKey;

  /// 己方 controller（0/1）。离场落点 / 牌堆归属按它区分。
  final int myController;
  final VfxRuntime? runtime;

  /// 卡槽 label → 槽位（侧区只有 label）。
  final Map<String, ZoneSlot3D> _slotByLabel;

  final Map<String, CardMotion> _byKey = {};

  /// 牌堆实例：label（self_deck / opp_grave …）及槽位 key 反查。
  final Map<String, PileComponent> _pilesByLabel = {};
  final Map<String, PileComponent> _pilesByKey = {};
  String? _hoveredKey;
  Map<String, FieldCard> _snapshot = {};

  /// 场上卡动画补间引擎（所有卡共用一条 tick）。
  final TweenEngine3D _tweens = TweenEngine3D();

  /// 离场落地回调（世界坐标，y=0 地砖面），由 [Duel3DGame] 注入。
  void Function(CardExit exit, Vector3 ground)? onExitLanded;

  /// 卡片点击回调：参数是被点中的卡槽 key。由 [Duel3DGame] 注入。
  void Function(String zoneKey)? onCardTap;

  /// 槽位 id → 卡槽组件。
  final Map<String, SlotComponent> _zones = {};

  /// 槽位 id → 高亮态。
  ///
  /// 高亮可能在装配前就下发（桥接层按快照刷），所以网格自己也存一份，
  /// 槽位组件建好后补上。
  final Map<String, SlotHighlight> _highlights = {};

  /// 贴图 key → 共用贴图（同角色卡位共用一张）。
  final Map<String, Texture> _fillTextureByKey = {};

  /// 贴图 key → 代表槽位（重烘焙时要它的 role/side）。
  final Map<String, ZoneSlot3D> _probeSlotByKey = {};

  /// 场地底板材质（热重载时整张贴图要重烘焙，必须留住引用）。
  late final UnlitMaterial _fieldMaterial;

  // ───────────────────────── 槽位：装配 / 高亮 ─────────────────────────

  @override
  Future<void> onLoad() async {
    _fieldMaterial = UnlitMaterial(
      albedoTexture: await ImageTexture.create(await paintZoneField()),
    );
    await add(
      MeshComponent(
        mesh: PlaneMesh(
          size: Vector2(Field3DLayout.fieldW, Field3DLayout.fieldD),
          material: _fieldMaterial,
        ),
        position: Vector3(0, 0, 0),
      ),
    );

    for (final slot in slots) {
      final fillKey = _textureKey(slot);
      _probeSlotByKey[fillKey] ??= slot;
      final fillTexture = _fillTextureByKey[fillKey] ??=
          await ImageTexture.create(await paintZoneSlot(slot));

      // 短码贴图由 SlotComponent 自己烘焙/持有，网格只共享填充底纹。
      final zone = SlotComponent(slot: slot, fillTexture: fillTexture);
      zone.highlight = _highlights[slot.id] ?? SlotHighlight.none;
      _zones[slot.id] = zone;
      await add(zone);
    }
  }

  /// Flutter 热重载：地板与贴片都是 Canvas 程序化烘焙的，只换方法体不会
  /// 重画，这里全部重烘焙一次（失败保持旧贴图，不抛进游戏循环）。
  @override
  void onHotReload() {
    super.onHotReload();
    if (!isLoaded) return;
    for (final pile in _pilesByLabel.values) {
      pile.onHotReload();
    }
    unawaited(_rebakeStaticTextures().catchError((Object _) {}));
  }

  Future<void> _rebakeStaticTextures() async {
    _fieldMaterial.albedoTexture = await ImageTexture.create(
      await paintZoneField(),
    );
    for (final entry in _probeSlotByKey.entries) {
      final texture = await ImageTexture.create(
        await paintZoneSlot(entry.value),
      );
      _fillTextureByKey[entry.key] = texture;
      for (final zone in _zones.values) {
        if (_textureKey(zone.slot) == entry.key) {
          zone.updateFillTexture(texture);
        }
      }
    }
  }

  String _textureKey(ZoneSlot3D slot) {
    // 贴片内容只由边框色（内沿柔光的颜色）决定，所以 key 只要能区分出
    // 柔光色即可，不必细到单个槽位。
    if (slot.isSideZone) return 'side:${slot.role.name}';
    if (slot.role == ZoneRole.extraMonster) return 'emz';
    return 'card:${slot.role.name}:${slot.side.name}';
  }

  /// 设置某槽位的高亮态。接受区域 key（controller_zone_sequence，EMZ 双方
  /// key 都可）或 slot.id/label；内部统一翻译为 slot.id。
  void setSlotHighlight(String key, SlotHighlight highlight) {
    final id = _slotByKey[key]?.id ?? key;
    _highlights[id] = highlight;
    _zones[id]?.highlight = highlight;
  }

  /// 某槽位当前的高亮态（测试/调试用）。
  SlotHighlight highlightOf(String key) {
    final id = _slotByKey[key]?.id ?? key;
    return _zones[id]?.highlight ?? _highlights[id] ?? SlotHighlight.none;
  }

  /// 一次性应用一组高亮（**只写变化项**）。
  ///
  /// 逐个"先全清、再写回"会让没变的高亮槽位脉冲相位归零：连锁 / 选择窗口
  /// 每来一条消息就闪一下（实机表现=召唤、发动效果时整片场地在闪）。这里
  /// 与当前状态求差，只更新真正变化的槽位。
  void applyHighlights(Map<String, SlotHighlight> next) {
    final target = <String, SlotHighlight>{};
    for (final entry in next.entries) {
      if (entry.value == SlotHighlight.none) continue;
      target[_slotByKey[entry.key]?.id ?? entry.key] = entry.value;
    }
    final changed = <String>{
      for (final entry in _highlights.entries)
        if (target[entry.key] != entry.value) entry.key,
      for (final entry in target.entries)
        if (_highlights[entry.key] != entry.value) entry.key,
    };
    for (final id in changed) {
      final value = target[id] ?? SlotHighlight.none;
      if (value == SlotHighlight.none) {
        _highlights.remove(id);
      } else {
        _highlights[id] = value;
      }
      _zones[id]?.highlight = value;
    }
  }

  /// 清掉全部高亮。
  void clearHighlights() {
    _highlights.clear();
    for (final zone in _zones.values) {
      zone.highlight = SlotHighlight.none;
    }
  }

  // ───────────────────────── 场上卡：查询 / UI 状态 / 快照 / 动画 / 拾取 ─────────────────────────

  @override
  void update(double dt) {
    super.update(dt);
    _tweens.tick(dt);
    _reapStuckExits(dt);
  }

  /// 离场补间超过 [stuckExitSeconds] 还没收尾时的兜底摘卡。
  ///
  /// 正常路径是补间 `onComplete` 里摘卡；可一旦补间被后续补间覆盖、补间
  /// 引擎被清、或热重载打断，`_byKey` 里就会留一张永远不动的残影（实机
  /// 表现：Link 素材送墓后还留在场上）。这里按时间兜底，幅度取最长离场
  /// （倒地 0.45s / 飞牌 0.26s）的两倍多。
  void _reapStuckExits(double dt) {
    List<String>? stuck;
    for (final entry in _byKey.entries) {
      final motion = entry.value;
      if (!motion.dying && !motion.exiting) continue;
      motion.exitAge += dt;
      if (motion.exitAge > stuckExitSeconds) (stuck ??= []).add(entry.key);
    }
    if (stuck == null) return;
    for (final key in stuck) {
      debugPrint('zoneGrid: 离场补间超时，兜底摘卡 $key');
      _byKey.remove(key)?.card.removeFromParent();
    }
  }

  /// 离场演出的兜底期限（秒）：正常最慢 0.45s 收尾。
  static const double stuckExitSeconds = 1.2;

  // ───────────────────────── 查询 ─────────────────────────

  /// 某卡槽上的卡片可视化组件（未知 key 返回 null）。
  CardComponent? at(String zoneKey) =>
      _byKey[zoneKey]?.card ?? _pilesByKey[zoneKey]?.topCard;

  /// 当前场地上实际挂着的卡位 key（含正在播离场补间的卡）。
  ///
  /// 高亮/连锁角标/红点的同步必须按它遍历，而不是按 board 的卡表：
  /// 演示页（debug）的卡是直接喂 zoneGrid 的，board 里没有，按 board
  /// 遍历会让 CL 角标、描边、红点全部静默不生效。
  Iterable<String> get occupiedKeys sync* {
    yield* _byKey.keys;
    for (final pile in _pilesByLabel.values) {
      if (pile.topCard == null) continue;
      yield pile.primaryKey;
    }
  }

  /// 卡槽的世界坐标（卡中心）。未知 key 返回 null。
  Vector3? slotCardCenter(String zoneKey) {
    final slot = _slotByKey[zoneKey];
    return slot == null ? null : Field3DLayout.cardCenter(slot);
  }

  /// 卡槽地砖中心（y=0，效果落点用）。未知 key 返回 null。
  Vector3? slotGroundCenter(String zoneKey) => _slotByKey[zoneKey]?.center;

  // ───────────────────────── UI 状态（外部决定）─────────────────────────

  /// 整卡描边高亮：可点选的卡。
  void setSelectable(String zoneKey, bool value) {
    final pile = _pilesByKey[zoneKey];
    if (pile != null) {
      pile.setSelectable(value);
      return;
    }
    _byKey[zoneKey]?.card.selectable = value;
  }

  /// 鼠标悬停的卡槽（null 清除）：只把边框提亮一档，不移动卡。
  ///
  /// 3D 场地是透视投影、卡在屏幕上偏小，没有 hover 反馈时点击像碰运气
  ///（room1 的 2D 场地有 MouseRegion + hover 高亮，这是明显的手感差距）。
  void setHovered(String? zoneKey) {
    if (zoneKey == _hoveredKey) return;
    _hoveredKey = zoneKey;
    for (final entry in _byKey.entries) {
      entry.value.card.hovered = entry.key == _hoveredKey;
    }
    for (final pile in _pilesByLabel.values) {
      pile.setHovered(
        _hoveredKey != null && pile.slot.slotKeys.contains(_hoveredKey),
      );
    }
  }

  /// 当前悬停的卡槽 key（测试 / 调试用）。
  String? get hoveredKey => _hoveredKey;

  /// 左上角连锁序列（null 清除）；negated 时画无效样式。
  void setChainSequence(String zoneKey, int? sequence, {bool negated = false}) {
    final pile = _pilesByKey[zoneKey];
    if (pile != null) {
      pile.setChainSequence(sequence, negated: negated);
      return;
    }
    final card = _byKey[zoneKey]?.card;
    if (card == null) return;
    card.chainNegated = negated;
    card.chainSequence = sequence;
  }

  /// 按**区域 label**（self_grave / opp_removed / self_extra …）写连锁角标。
  ///
  /// 侧区的卡在 _byKey 里用的是卡槽 key（0_16_0 这种），而连锁映射按区域
  /// 归并（墓地整叠共用一个序号），所以这里按 label 反查。
  void setChainSequenceByLabel(
    String label,
    int? sequence, {
    bool negated = false,
  }) {
    final pile = _pilesByLabel[label];
    if (pile != null) {
      pile.setChainSequence(sequence, negated: negated);
      return;
    }
    for (final motion in _byKey.values) {
      if (motion.slot.label != label) continue;
      motion.card.chainNegated = negated;
      motion.card.chainSequence = sequence;
      return;
    }
  }

  /// 按 label（self_deck / opp_extra …）直接取牌堆组件操作其自身表现。
  PileComponent? pileOf(String label) => _pilesByLabel[label];

  /// 右上角红点提醒。
  void setAlert(String zoneKey, bool value) {
    final pile = _pilesByKey[zoneKey];
    if (pile != null) {
      pile.setAlert(value);
      return;
    }
    _byKey[zoneKey]?.card.alert = value;
  }

  // ───────────────────────── 快照 ─────────────────────────

  void applySnapshot(
    Map<String, FieldCard> next, {
    bool animateAdded = true,
    Map<String, CardExit> exits = const {},
    Map<String, int> stackCounts = const {},
    Set<String> skipEntranceFor = const {},
  }) {
    // 牌堆只吃张数与顶牌状态；即使场上卡没有 diff，牌堆计数也必须更新。
    _syncPiles(next, stackCounts);
    final diff = diffFieldCards(_snapshot, next);
    // 离场以「卡层实际持有的卡」为准，而不是只信 prev→next 的 diff：
    // _snapshot 一旦在某一帧被推进却没把卡摘掉（异常中断、热重载、竞态），
    // 这张卡就再也不会出现在任何 diff.removed 里，实机表现就是「素材已经
    // 送墓，残影却永远留在场上」。这里每次都用 next 对账，幂等兜底。
    final leaving = <String>[
      for (final entry in _byKey.entries)
        if (!next.containsKey(entry.key) &&
            !entry.value.dying &&
            !entry.value.exiting)
          entry.key,
    ];
    // 需要建立牌的卡：diff.added + 「快照有、卡层没有」的反向对账（上一帧
    // 若在 added 处理前中断，_snapshot 已认为它在场，added 不再触发）。
    // 只收有槽位的 key：手牌区等不立牌，否则每帧都会空转补一次。
    final spawning = <String>{
      for (final key in diff.added.keys)
        if (_isFieldCardKey(key)) key,
      for (final key in next.keys)
        if (!_byKey.containsKey(key) && _isFieldCardKey(key)) key,
    };
    if (diff.isEmpty && leaving.isEmpty && spawning.isEmpty) return;
    final staleLeaving = leaving.any((key) => !diff.removed.containsKey(key));
    _snapshot = Map.of(next);
    if (staleLeaving) {
      debugPrint(
        'zoneGrid: 对账摘除残影 $leaving（本帧 diff.removed='
        '${diff.removed.keys.toList()}）',
      );
    }

    for (final key in leaving) {
      final motion = _byKey[key];
      if (motion == null) continue;
      try {
        _removeMotion(key, motion, exits[key]);
      } catch (error) {
        // 单张卡的离场演出出错不能拖累同帧的其它素材（同帧多张同时离场
        // 是 Link 召唤的常态）：直接摘掉这张，保证场上不再有残影。
        debugPrint('zoneGrid: 摘卡失败 $key -> $error');
        motion.card.removeFromParent();
        _byKey.remove(key);
      }
    }
    // 立牌按「新快照里有、卡层里没有」补齐：逻辑上等于 diff.added，
    // 但反方向也兜住——上一帧若在 added 处理前中断，_snapshot 已经认为这张
    // 牌在场，此后再也不会触发 added，卡就永远不出现。
    for (final key in spawning) {
      // 召唤/盖放的那张卡由桥接层播专属入场演出（summon/set/flip），
      // 这里跳过默认的 appear，避免两条补间同时写 scale。
      _spawn(
        key,
        next[key]!,
        animate: animateAdded && !skipEntranceFor.contains(key),
      );
    }
    for (final entry in diff.updated.entries) {
      final motion = _byKey[entry.key];
      if (motion == null) continue;
      motion.card.setFace(
        code: entry.value.code,
        faceDown: Field3DLayout.isFacedown(entry.value.position),
      );
      motion.card.overlayCount = entry.value.overlayCount;
      motion.card.counters = entry.value.counters;
      // 额外怪兽区的角标是**素材数**：素材变化要立刻反映到右下角。
      if (motion.slot.role == ZoneRole.extraMonster) {
        motion.card.count = entry.value.overlayCount;
      }
      motion.updatePose(entry.value.position);
    }
  }

  /// 摘掉一张已经离场的卡：能给出落点就飞过去，否则原地倒地。
  ///
  /// 演出期间卡仍留在 [_byKey] 里（[at] 查得到、位置在动），补间收尾时
  /// 再真正摘除；[CardMotion.exitAge] 另有超时兜底。
  void _removeMotion(String key, CardMotion motion, CardExit? exit) {
    // 已经在演出的卡：收起即可，别叠第二条离场补间。
    if (motion.dying) {
      motion.card.removeFromParent();
      _byKey.remove(key);
      return;
    }
    void finish() {
      // 槽位可能已经被新卡占用（离场演出还没播完就又来了一张）：这时旧立牌
      // 已经由 _spawn 摘掉，既不能再从表里划卡，也不要重复 detach。
      if (!identical(_byKey[key], motion)) return;
      _byKey.remove(key);
      motion.card.removeFromParent();
    }

    final target = exit == null ? null : _exitTarget(key, exit);
    if (exit == null || target == null) {
      motion.die(onDone: finish);
      return;
    }
    motion.playExit(
      exit,
      target,
      onDone: () {
        if (exit == CardExit.grave) {
          playGraveLanding(Vector3(target.x, 0, target.z));
        } else if (exit == CardExit.deck) {
          final prefix = key.startsWith('${myController}_') ? 'self' : 'opp';
          _pilesByLabel['${prefix}_deck']?.playDeckTopPulse();
        }
        onExitLanded?.call(exit, Vector3(target.x, 0, target.z));
        finish();
      },
    );
  }

  /// 同步四类牌堆的张数与顶牌：计数可来自快照条数，也可由调用方显式
  /// 传入 [explicit]（主卡组不在快照里，必须显式给）。
  void _syncPiles(Map<String, FieldCard> next, Map<String, int> explicit) {
    final counts = <String, int>{};
    for (final key in next.keys) {
      final parsed = parseZoneKey(key);
      if (parsed == null) continue;
      final prefix = parsed.controller == myController ? 'self' : 'opp';
      final label = switch (parsed.zone) {
        CARD_ZONE_GRAVE => '${prefix}_grave',
        CARD_ZONE_REMOVED => '${prefix}_banish',
        CARD_ZONE_EXTRA => '${prefix}_extra',
        CARD_ZONE_DECK => '${prefix}_deck',
        _ => null,
      };
      if (label == null) continue;
      counts[label] = (counts[label] ?? 0) + 1;
    }
    for (final entry in explicit.entries) {
      counts[entry.key] = entry.value;
    }
    for (final pile in _pilesByLabel.values) {
      pile.applyState(
        count: counts[pile.slot.label] ?? 0,
        top: next[pile.primaryKey],
      );
    }
  }

  /// 盖放卡换位：单槽压顶脉冲 + 淡紫粒子（场地区域内的卡牌状态反馈）。
  void playSetCardShuffle(String zoneKey) {
    final vfx = runtime;
    final at = slotCardCenter(zoneKey);
    if (vfx == null || at == null) return;
    final mat = UnlitMaterial(albedoColor: const ui.Color(0xFFE9FBFF));
    final plate = MeshComponent(
      mesh: PlaneMesh(size: Vector2(0.62, 0.90), material: mat),
      position: at + Vector3(0, 0.05, 0),
    );
    vfx.spawnTransient(plate, ttl: 0.28);
    vfx.tweens.addScalar(
      ScalarTween(
        from: 0.0,
        to: 1.0,
        duration: 0.28 * 0.4,
        ease: easeOutCubic,
        apply: (a) => mat.albedoColor = const ui.Color(
          0xFFE9FBFF,
        ).withValues(alpha: a * 0.85),
        onComplete: () {
          vfx.tweens.addScalar(
            ScalarTween(
              from: 1.0,
              to: 0.0,
              duration: 0.28 * 0.6,
              apply: (a) => mat.albedoColor = const ui.Color(
                0xFFE9FBFF,
              ).withValues(alpha: a * 0.85),
            ),
          );
        },
      ),
    );
    vfx.tweens.addVector(
      Vector3Tween(
        from: at + Vector3(0, 0.06, 0),
        to: at + Vector3(0, 0.032, 0),
        duration: 0.28,
        ease: easeOutCubic,
        apply: (v) => plate.position.setFrom(v),
      ),
    );
    vfx.particles.burst(
      origin: at + Vector3(0, 0.12, 0),
      color: const ui.Color(0xFFD9C7FF),
      count: 8,
      speed: 1.1,
      life: 0.45,
    );
  }

  /// 送墓落地：清白闪亮（贴地扩散白环 + 竖直白光片 + 白色粒子）。
  void playGraveLanding(Vector3 at) {
    final vfx = runtime;
    if (vfx == null) return;
    final ringMat = UnlitMaterial(albedoColor: const ui.Color(0xFFFFFFFF));
    final ring = MeshComponent(
      mesh: RingMesh(innerRadius: 0.16, outerRadius: 0.24, material: ringMat),
      position: at + Vector3(0, 0.03, 0),
    );
    vfx.spawnTransient(ring, ttl: 0.34);
    vfx.tweens.addVector(
      Vector3Tween(
        from: Vector3.all(0.4),
        to: Vector3.all(2.6),
        duration: 0.34,
        ease: easeOutCubic,
        apply: (v) => ring.scale.setFrom(v),
      ),
    );
    vfx.tweens.addScalar(
      ScalarTween(
        from: 0.95,
        to: 0.0,
        duration: 0.34,
        apply: (a) => ringMat.albedoColor = const ui.Color(
          0xFFFFFFFF,
        ).withValues(alpha: a),
      ),
    );
    final flashMat = UnlitMaterial(albedoColor: const ui.Color(0xFFFFFFFF));
    final flash = MeshComponent(
      mesh: PlaneMesh(size: Vector2(1, 1), material: flashMat),
      position: at + Vector3(0, 0.12, 0),
      rotation: Quaternion.euler(0, 1.5707963, 0),
    );
    vfx.spawnTransient(flash, ttl: 0.22);
    vfx.tweens.addVector(
      Vector3Tween(
        from: Vector3.all(0.25),
        to: Vector3.all(1.5),
        duration: 0.22,
        ease: easeOutCubic,
        apply: (v) => flash.scale.setFrom(v),
      ),
    );
    vfx.tweens.addScalar(
      ScalarTween(
        from: 0.9,
        to: 0.0,
        duration: 0.22,
        apply: (a) => flashMat.albedoColor = const ui.Color(
          0xFFFFFFFF,
        ).withValues(alpha: a),
      ),
    );
    vfx.particles.burst(
      origin: at + Vector3(0, 0.1, 0),
      color: const ui.Color(0xFFE9FBFF),
      count: 18,
      speed: 2.4,
      life: 0.45,
      size: 0.08,
    );
  }

  /// 直接清场（新对局/离房）。
  void clearAll() {
    _snapshot.clear();
    for (final motion in _byKey.values) {
      motion.card.removeFromParent();
    }
    for (final pile in _pilesByLabel.values) {
      pile.clear();
    }
    _byKey.clear();
    _tweens.clear();
  }

  void _spawn(String key, FieldCard card, {bool animate = true}) {
    final slot = _slotByKey[key];
    if (slot == null) return; // 手牌/额外等区域不立卡
    if (isPileSlot(slot)) return; // 牌堆由 PileComponent 负责，不立场卡
    // 同一槽位可能在上一次离场演出还没收尾时又来了新卡（回手再上场、
    // 素材被重新放置）：旧立牌立刻摘掉，别留在场上变成第二张。
    _byKey.remove(key)?.card.removeFromParent();
    final isSelf = key.startsWith('${myController}_');
    final component = CardComponent(
      code: card.code,
      faceDown: Field3DLayout.isFacedown(card.position),
      overlayCount: card.overlayCount,
    );
    component.counters = card.counters;
    if (slot.role == ZoneRole.extraMonster) {
      component.count = card.overlayCount;
    }

    component.hovered = key == _hoveredKey;
    final motion = CardMotion(
      slot: slot,
      card: component,
      cardPosition: card.position,
      faceOpponent: !isSelf,
      engine: _tweens,
    );
    _byKey[key] = motion;
    add(component);
    motion.place();
    // 侧区（墓地/除外/额外卡组/场地魔法）只展示最上面那张，卡是「已经
    // 在那儿」的，不该再播一次登场；只有怪兽区/魔陷区才做缩放登场。
    if (animate && !slot.isSideZone) {
      motion.playEntrance(CardEntrance.appear);
    }
  }

  // ───────────────────────── 动画（对外按 key 调用）─────────────────────────

  void playEntrance(String zoneKey, CardEntrance entrance) {
    _byKey[zoneKey]?.playEntrance(entrance);
  }

  void playExit(
    String zoneKey,
    CardExit exit,
    Vector3 target, {
    void Function()? onDone,
  }) {
    _byKey[zoneKey]?.playExit(exit, target, onDone: onDone);
  }

  /// 攻击前扑（命中瞬间回调）。
  void lunge(String zoneKey, Vector3 target, {void Function()? onImpact}) =>
      _byKey[zoneKey]?.lunge(target, onImpact: onImpact);

  /// 受击滑退。
  void shove(String zoneKey, Vector3 awayDir) =>
      _byKey[zoneKey]?.shove(awayDir);

  /// 点按即时反馈：卡片快速缩一下再弹回（1 → 0.94 → 1，约 110ms）。
  ///
  /// key 不存在（空槽位 / 不在立牌层的区域，如手牌）时静默忽略；卡片正在
  /// [CardMotion.die] / [CardMotion.playExit] 的离场演出中也忽略——离场补间
  /// 正在写 scale，再叠一条按压会互相覆盖（实机表现为残影抖一下）。
  void pressKey(String zoneKey) {
    final motion = _byKey[zoneKey];
    if (motion == null || motion.dying || motion.exiting) return;
    motion.press();
  }

  /// 离场落点：按 key 的 controller 前缀选己方/对方侧区。
  Vector3? _exitTarget(String zoneKey, CardExit exit) {
    final prefix = zoneKey.startsWith('${myController}_') ? 'self' : 'opp';
    final label = switch (exit) {
      CardExit.grave => '${prefix}_grave',
      CardExit.deck => '${prefix}_deck',
      CardExit.extra => '${prefix}_extra',
    };
    final slot = _slotByLabel[label];
    return slot == null ? null : Field3DLayout.cardCenter(slot);
  }

  /// 射线拾取：命中最近一张卡的卡槽 key（纯查询，不派发）。
  String? hitTest(Ray3D ray) {
    String? bestKey;
    var bestT = double.infinity;
    for (final entry in _byKey.entries) {
      if (entry.value.dying) continue;
      final t = entry.value.card.rayDistance(ray);
      if (t != null && t < bestT) {
        bestT = t;
        bestKey = entry.key;
      }
    }
    for (final pile in _pilesByLabel.values) {
      final t = pile.hitDistance(ray);
      if (t != null && t < bestT) {
        bestT = t;
        bestKey = pile.primaryKey;
      }
    }
    return bestKey;
  }

  /// 点一下：命中最近的卡后由本层派发 [onCardTap]，返回卡槽 key。
  ///
  /// [CardComponent] 只负责几何命中；业务分发留在容器，避免卡片反向
  /// 持有“自己在哪个区域”的上下文。
  String? tapAt(Ray3D ray) {
    final key = hitTest(ray);
    if (key == null) return null;
    onCardTap?.call(key);
    return key;
  }

  /// 场地底图：1400×1000 = 7:5，1 世界单位 = 200px。
  ///
  /// 设计稿 F00 的关键特征：**场地是平的**——卡位内外同色（实测卡位内
  /// (16,44,67)、缝隙 (15,44,69)，肉眼不可分），卡位完全靠霓虹描边读出
  /// 形状。任何「面板提亮」都会把场地画成一堆凸起的方块，所以这里只画
  /// 线、不画块。
}
