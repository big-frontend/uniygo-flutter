import 'package:biz/duel/states/field_card.dart';
import 'package:duelink/duelink.dart'
    show CARD_ZONE_DECK, CARD_ZONE_MZONE, POS_DEFENSE, POS_FACEDOWN;
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/material.dart';

import 'package:duel_room1/field/components/card/card_component.dart';
import 'package:duel_room1/field/components/zone/slot_component.dart';
import 'package:duel_room1/field/components/zone/zone_slot_spec.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/field/vfx/deck_shuffle_effect.dart';
import 'package:duel_room1/field/models/flame_field_snapshot.dart';

/// 场上卡组件层：**场地相关的一切**都在这里，卡片本体（[CardComponent]）
/// 只管画成什么样。
///
/// 职责（2D 版对照 duel_room3 的同名组件）：
/// - 摆放：卡槽规格 → 卡槽世界坐标；守备横置由 [CardComponent.rotated]
///   负责（r1 没有 3D yaw / 对方 180° 点对称，场地朝向由卡槽规格烘焙）。
/// - 生命周期：快照 → 为每个卡槽创建 / 原地更新 / 回收 [CardComponent]。
/// - 动画：场地卡本身不做位移演出（登场/送墓/移动飞行在 field/vfx/），
///   这一层维护卡片状态切换与连锁角标计时等视觉状态。
/// - 交互：主点击 / hover / 右键都收敛在 [CardComponent]；空槽位没有卡
///   主点击时由卡体让出、冒泡到本组件的 44px 最近卡槽路由（放置/检视），
///   hover 再由卡体回写驱动槽位缩放。
/// - UI 状态：选择/放置高亮、连锁序号、可发动红点、牌堆数量都在这里
///   决定，再写给卡槽 / [CardComponent]（它们自己不做判断）。
class ZoneGridComponent extends PositionComponent
    with HasGameReference<DuelFieldGame>, TapCallbacks {
  final Function(FieldCard? card, int? code)? onCardSelect;
  final void Function(String zoneKey)? onZoneInspect;

  /// 点击可放置槽位（MSG_SELECT_PLACE）的回调（槽位 key 为
  /// `controller_zone_sequence`）。
  final void Function(String slotKey)? onPlaceSlotTap;

  ZoneGridComponent({
    this.onCardSelect,
    this.onZoneInspect,
    this.onPlaceSlotTap,
  });

  /// 槽位静态规格（布局期确定，整场对局复用）；与 [_slots] 一一对应。
  /// 朝向（self/opp）在首次构建时从快照烘焙，若
  /// [FlameFieldSnapshot.myController] 变化（首次真实状态晚于布局构建时）
  /// 需整体重建，见 [rebuild]。
  late List<ZoneSlotSpec> _specs;
  final List<CardSlotComponent> _slots = [];

  /// 与 [_slots] 一一对应的卡体；生命周期完全由本组件持有。
  final List<CardComponent> _cards = [];

  /// 每个槽位当前解析出的场上卡（点卡/右键分发读取，避免闭包捕获过期值）。
  final List<FieldCard?> _fieldCards = [];

  /// 构建 [_specs] 时使用的 myController（朝向一致性校验）。
  int? _specsController;

  // 洗牌动效按侧各自跟踪（快照里是每侧独立 tick）：双方洗牌消息
  // 同帧到达时两侧的动效都要播放，不能互相吞掉。
  int _lastSelfDeckShuffleTick = 0;
  int _lastOppDeckShuffleTick = 0;
  int _lastSelfExtraShuffleTick = 0;
  int _lastOppExtraShuffleTick = 0;

  /// 当前状态快照（widget 层经游戏推入）。
  FlameFieldSnapshot get _snapshot => game.snapshot;

  /// 卡槽列表（只读；测试 / 调试用）。
  List<CardSlotComponent> get slots => List.unmodifiable(_slots);

  /// 卡槽 key → 槽位下标。接受场上卡槽 key（EMZ 双方 key 都可）、
  /// 区域堆命名 key（self_grave 等）与卡组命名 key（self_deck）。
  int? _indexOfZoneKey(String zoneKey) {
    if (_slots.isEmpty) return null;
    for (var i = 0; i < _specs.length; i++) {
      final spec = _specs[i];
      if (spec.slotKeys.contains(zoneKey) ||
          spec.inspectZoneKey == zoneKey ||
          spec.chainSlotKey == zoneKey) {
        return i;
      }
    }
    return null;
  }

  /// 某卡槽 / 区域上的卡片组件（未知 key 返回 null）。
  CardComponent? at(String zoneKey) {
    final index = _indexOfZoneKey(zoneKey);
    return index == null ? null : _cards[index];
  }

  /// 某卡槽当前的选择/放置高亮态（测试 / 调试用）。
  CardSlotHighlight highlightOf(String zoneKey) {
    final index = _indexOfZoneKey(zoneKey);
    return index == null ? CardSlotHighlight.none : _slots[index].highlight;
  }

  @override
  void onMount() {
    super.onMount();
    // 热重载重建（DuelFieldGame 热重载）时游标从当前快照续起，
    // 避免把重建前最后一次洗牌动效重播一次。
    _lastSelfDeckShuffleTick = _snapshot.selfDeckShuffleTick;
    _lastOppDeckShuffleTick = _snapshot.oppDeckShuffleTick;
    _lastSelfExtraShuffleTick = _snapshot.selfExtraShuffleTick;
    _lastOppExtraShuffleTick = _snapshot.oppExtraShuffleTick;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _spawnShuffleEffects();
  }

  /// 监听主卡组/额外卡组洗切信号（每侧独立 tick），在对应槽位播放动效。
  ///
  /// 落点取自 [DuelFieldLayout.deckSlotPos]/[DuelFieldLayout.extraSlotPos]，
  /// 与 buildZoneSlotSpecs 的 DECK/EXTRA 槽位一致（shuffle_slot_test 锁定）。
  void _spawnShuffleEffects() {
    final snapshot = _snapshot;
    if (snapshot.selfDeckShuffleTick != _lastSelfDeckShuffleTick) {
      _lastSelfDeckShuffleTick = snapshot.selfDeckShuffleTick;
      _spawnShuffleAt(DuelFieldLayout.deckSlotPos(isSelf: true));
    }
    if (snapshot.oppDeckShuffleTick != _lastOppDeckShuffleTick) {
      _lastOppDeckShuffleTick = snapshot.oppDeckShuffleTick;
      _spawnShuffleAt(DuelFieldLayout.deckSlotPos(isSelf: false));
    }
    if (snapshot.selfExtraShuffleTick != _lastSelfExtraShuffleTick) {
      _lastSelfExtraShuffleTick = snapshot.selfExtraShuffleTick;
      _spawnShuffleAt(DuelFieldLayout.extraSlotPos(isSelf: true));
    }
    if (snapshot.oppExtraShuffleTick != _lastOppExtraShuffleTick) {
      _lastOppExtraShuffleTick = snapshot.oppExtraShuffleTick;
      _spawnShuffleAt(DuelFieldLayout.extraSlotPos(isSelf: false));
    }
  }

  void _spawnShuffleAt(Offset boardPos) {
    game.world.add(
      DeckShuffleEffect(position: Vector2(boardPos.dx, boardPos.dy)),
    );
  }

  /// 布局期一次性创建全部槽位与卡体；之后快照变化只原地更新内容，
  /// 不再销毁重建组件（消除对局中"组件拆装帧"导致的棋盘闪动，
  /// 同时保留卡图缓存与 hover 动画状态）。
  ///
  /// 例外：首次构建可能早于第一份真实快照（此时快照是 empty()
  /// 占位，myController=0）；当真实 myController 到达且与烘焙朝向
  /// 不一致时，销毁重建全部槽位修正朝向（一场对局至多发生一次）。
  void rebuild() {
    final snapshot = _snapshot;
    if (_slots.isEmpty || _specsController != snapshot.myController) {
      _buildAllSlots(snapshot);
      return;
    }
    for (var i = 0; i < _slots.length; i++) {
      _syncSlot(_specs[i], i, snapshot);
    }
  }

  void _buildAllSlots(FlameFieldSnapshot snapshot) {
    // 朝向变化触发的重建：先移除旧槽位（卡体是槽位子节点，一并回收）。
    for (final slot in _slots) {
      slot.removeFromParent();
    }
    _slots.clear();
    _cards.clear();
    _fieldCards.clear();

    _specs = buildZoneSlotSpecs(snapshot);
    _specsController = snapshot.myController;
    for (final spec in _specs) {
      final slot = CardSlotComponent(label: spec.label, isEMZ: spec.isEMZ)
        ..position = Vector2(spec.boardX, spec.boardY);
      final card =
          CardComponent(
              width: CardSlotComponent.cardWidth,
              height: CardSlotComponent.cardHeight,
            )
            // 与旧槽位视觉热区一致：卡 66×94 → 80×100；hover/右键也在
            // 卡体内判定（空槽位的主点击仍冒泡给本组件的 44px 动态槽位路由）。
            ..hitPaddingX =
                (DuelFieldLayout.slotHitWidth - CardSlotComponent.cardWidth) / 2
            ..hitPaddingY =
                (DuelFieldLayout.slotHitHeight - CardSlotComponent.cardHeight) /
                2;
      slot.attachCard(card);
      _slots.add(slot);
      _cards.add(card);
      _fieldCards.add(null);
      add(slot);
    }
    for (var i = 0; i < _slots.length; i++) {
      _syncSlot(_specs[i], i, snapshot);
    }
  }

  /// 单槽原地同步：从快照解析卡与高亮/放置态，更新槽位 chrome 与卡体。
  void _syncSlot(ZoneSlotSpec spec, int index, FlameFieldSnapshot snapshot) {
    final slot = _slots[index];
    final card = _cards[index];
    final interaction = resolveSlotInteraction(snapshot, spec.slotKeys);
    // 移动飞牌期间目标槽位先不显示该卡（飞行落地后解除隐藏并重建）。
    final concealed = game.concealedMoveTargetKeys;
    final fieldCard = spec.slotKeys.any(concealed.contains)
        ? null
        : spec.resolveCard(snapshot);
    final count = spec.resolveCount?.call(snapshot);
    final activatable =
        spec.inspectZoneKey != null &&
        snapshot.activatableZoneKeys.contains(spec.inspectZoneKey);

    final VoidCallback? onTap = switch (spec.tapBehavior) {
      ZoneSlotTapBehavior.inspect => () => onZoneInspect?.call(
        spec.inspectZoneKey!,
      ),
      ZoneSlotTapBehavior.none => null,
      // 放置目标优先；默认点卡分发读取 [_fieldCards] 当前值，
      // 避免闭包捕获过期卡片。
      ZoneSlotTapBehavior.select =>
        interaction.placeTargetKey != null
            ? () => onPlaceSlotTap?.call(interaction.placeTargetKey!)
            : () => onCardSelect?.call(
                _fieldCards[index],
                _fieldCards[index]?.code,
              ),
    };

    slot.updateChrome(
      highlight: interaction.highlight,
      onTap: onTap,
      hasCard: fieldCard != null,
      count: count,
    );

    card
      // 主点击/hover/右键都收敛在 CardComponent：
      // - 有卡：卡体自己派发主点击；空槽位 onTap=null，主点击冒泡给本组件；
      // - hover：任意槽位（含空槽）都由卡体判定，再驱动槽位缩放；
      // - 右键：只有有卡时才有动作（与旧槽位逻辑一致）。
      ..onTap = fieldCard == null ? null : onTap
      ..onHoverChanged = ((hovered) => slot.setHovered(hovered))
      ..onSecondaryTap = fieldCard == null
          ? null
          : (() => _dispatchSecondary(index))
      ..setBodyVisible(fieldCard != null)
      ..chainSequence = spec.chainOrderOf(snapshot.chainOrderBySlotKey)
      ..alert = activatable
      ..count = fieldCard == null ? null : count;
    if (fieldCard != null) {
      applyFieldCardToCard(card, fieldCard, isMonster: spec.isMonster);
    }
    _fieldCards[index] = fieldCard;
  }

  /// 把一张场上卡的表示形式 / 数值转成 [CardComponent] 的显示状态。
  ///
  /// 抽成静态方法：CardComponent 不依赖 biz 模型，单测可直接验证映射。
  @visibleForTesting
  static void applyFieldCardToCard(
    CardComponent card,
    FieldCard fieldCard, {
    required bool isMonster,
  }) {
    final position = fieldCard.position;
    final isFacedown = (position & POS_FACEDOWN) != 0;
    final isDefense = (position & POS_DEFENSE) != 0;
    card
      ..setFace(
        code: fieldCard.code,
        faceDown: isFacedown,
        deckTop: fieldCard.zone == CARD_ZONE_DECK,
      )
      // 守备表示：仅怪兽卡横放；魔陷卡始终竖放。
      ..rotated = isDefense && fieldCard.zone == CARD_ZONE_MZONE
      // ATK/DEF 徽章只画在表侧怪兽上，不受横置旋转影响。
      ..setStats(
        visible: !isFacedown && isMonster,
        defense: isDefense,
        attack: fieldCard.attack,
        defenseValue: fieldCard.defense,
      );
  }

  void _dispatchSecondary(int index) {
    final game = this.game;
    if (!game.contextMenuEnabled) return;
    final card = _fieldCards[index];
    if (card == null) return;
    game.onFieldCardSecondaryTap?.call(card, card.code);
  }

  // ───────────────────────── 交互 ─────────────────────────

  CardSlotComponent? _slotAt(Vector2 point) {
    final zoom = game.camera.viewfinder.zoom;
    if (zoom <= 0) return null;
    final minWorldExtent = 44 / zoom;
    CardSlotComponent? nearest;
    var nearestDistance = double.infinity;
    for (final slot in _slots) {
      if (slot.onTap == null) continue;
      final dx = point.x - slot.position.x;
      final dy = point.y - slot.position.y;
      final halfWidth = (84.0 > minWorldExtent ? 84.0 : minWorldExtent) / 2;
      final halfHeight = (100.0 > minWorldExtent ? 100.0 : minWorldExtent) / 2;
      if (dx.abs() > halfWidth || dy.abs() > halfHeight) continue;
      final distance = dx * dx + dy * dy;
      if (distance < nearestDistance) {
        nearest = slot;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  /// 世界坐标 → 最近的可点卡槽（纯查询，不派发）。
  CardSlotComponent? hitTest(Vector2 worldPoint) => _slotAt(worldPoint);

  bool dispatchPrimaryTap(Vector2 worldPoint) {
    final slot = _slotAt(worldPoint);
    if (slot == null) return false;
    slot.onTap?.call();
    return true;
  }

  bool canDispatchPrimaryTap(Vector2 worldPoint) => _slotAt(worldPoint) != null;

  // TapCallbacks：场上卡层自己就是世界层的点击入口（本组件 position
  // 恒为原点，localPosition 即世界坐标）。
  @override
  bool containsLocalPoint(Vector2 point) => canDispatchPrimaryTap(point);

  @override
  void onTapUp(TapUpEvent event) => dispatchPrimaryTap(event.localPosition);
}
