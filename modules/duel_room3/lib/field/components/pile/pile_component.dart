import 'package:duel_room3/field/components/card/astral_sleeve.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../models/field_layout.dart';
import '../../util/raycast_3d.dart';
import '../card/card_badge.dart';
import '../card/card_component.dart';
import 'pile_effects.dart';
import 'package:biz/duel/states/duel_chain_state.dart';

/// 一摞牌堆组件：主卡组 / 额外卡组 / 墓地 / 除外各实例化一个。
///
/// 只负责牌堆自身的 UI 绘制与自身动效：
/// - 顶牌 [CardComponent]（公开区按卡面、盖放区按卡背）；
/// - 根据张数绘制底下最多 3 张错开的卡背叠层；
/// - 右下角剩余张数角标；
/// - 顶牌翻开动画（MSG_DECK_TOP 的卡背→卡面）；
/// - 自身的 selectable/hover/chain/alert 呈现状态。
///
/// 卡牌回到卡组、牌堆间联动等跨区飞行动效不属于本组件，仍由
/// ZoneGridComponent（场地区域组件）统一编排。
class PileComponent extends Component3D {
  PileComponent({required this.slot, required this.myController})
    : super(position: Field3DLayout.cardCenter(slot)) {
    _topCard = CardComponent(code: 0, faceDown: true)..opacity = 0;
    _topCard.scale = Vector3.zero();
    refreshOrientation();
    add(_topCard);
    add(_countBadge);
  }

  final ZoneSlot3D slot;
  final int myController;

  late final CardComponent _topCard;
  CardComponent? _revealCard;
  bool _pendingFlip = false;
  int _count = 0;

  final CardBadge _countBadge = CardBadge(
    size: Vector2(.34, .19),
    position: Vector3(0, .012, Field3DLayout.cardH / 2 - .04),
  );

  final UnlitMaterial _stackMaterial = UnlitMaterial(
    albedoColor: const ui.Color(0xFFFFFFFF),
  );
  final List<MeshComponent> _stackSlabs = [];
  bool _backTextureRequested = false;

  late final PileEffects _effects = PileEffects();

  void refreshOrientation() {
    final opponent = !slot.slotKeys.first.startsWith('${myController}_');
    final mirrored = opponent && Field3DLayout.symmetricOpponent;
    final yaw = mirrored ? math.pi : 0.0;
    rotation.setFrom(Quaternion.euler(yaw, 0, 0));
    _topCard.alignBadgesToTable(yaw);
    _countBadge.rotation.setFrom(Quaternion.euler(-yaw, 0, 0));
    final sign = mirrored ? -1.0 : 1.0;
    _countBadge.position.setValues(
      .13 * sign,
      .012,
      (Field3DLayout.cardH / 2 - .04) * sign,
    );
  }

  /// 当前牌堆顶牌；空堆或尚未同步时返回 null。
  CardComponent? get topCard => _count > 0 ? _topCard : null;

  /// 当前叠放的卡背层数（最多 3，测试/调试用）。
  int get stackLayerCount => _stackSlabs.length;

  /// 公开的卡组顶牌（翻转中的展示卡，测试/调试用）。
  CardComponent? get deckTopCard => _revealCard;

  /// 牌堆槽位 key（controller_zone_0）。
  String get primaryKey => slot.slotKeys.first;

  /// 同步牌堆状态：张数与顶牌（由 ZoneGridComponent 在快照更新时调用）。
  void applyState({required int count, FieldCard? top}) {
    _count = count < 0 ? 0 : count;
    // 部分 GPU 对透明贴图仍写入深度；空牌堆不绘制顶牌网格。
    _topCard.scale = _count == 0 ? Vector3.zero() : Vector3.all(1);
    if (_count <= 0) {
      _topCard.opacity = 0;
      _syncStack(0);
      _syncCount(0);
      return;
    }
    if (top != null) {
      _topCard.setFace(
        code: top.code,
        faceDown: Field3DLayout.isFacedown(top.position),
      );
    }
    _topCard.opacity = 1;
    _syncStack(_count);
    _syncCount(_count);
  }

  void _syncStack(int count) {
    final want = count <= 1 ? 0 : math.min(count - 1, 3);
    while (_stackSlabs.length < want) {
      final i = _stackSlabs.length;
      final slab = MeshComponent(
        mesh: PlaneMesh(
          size: Vector2(Field3DLayout.cardW * 0.98, Field3DLayout.cardH * 0.98),
          material: _stackMaterial,
        ),
        position: Vector3(0, -0.004 - 0.004 * i, 0.012 * (i + 1)),
      );
      _stackSlabs.add(slab);
      add(slab);
    }
    while (_stackSlabs.length > want) {
      _stackSlabs.removeLast().removeFromParent();
    }
    if (want > 0) _ensureBackTexture();
  }

  void _ensureBackTexture() {
    if (_backTextureRequested) return;
    _backTextureRequested = true;
    AstralSleeve.texture().then((texture) {
      _stackMaterial.albedoTexture = texture;
    });
  }

  void _syncCount(int count) {
    if (count <= 0) {
      _countBadge.hide();
      return;
    }
    _countBadge.show(() => CardBadge.count(count));
  }

  /// 卡组顶公开卡：null / 未翻转 / code<=0 时移除。
  void setDeckTop(DeckTopInfo? top) {
    if (top == null || !top.isReversed || top.code <= 0) {
      _pendingFlip = false;
      _revealCard?.removeFromParent();
      _revealCard = null;
      return;
    }
    final existing = _revealCard;
    if (existing != null) {
      if (!existing.isFlipping) {
        existing.setFace(code: top.code, faceDown: false);
      }
      if (_pendingFlip) {
        _pendingFlip = false;
        existing.playFlip();
      }
      return;
    }
    final card = CardComponent(code: top.code, faceDown: false);
    card.position.setFrom(Vector3(0, 0.03, 0));
    add(card);
    _revealCard = card;
    if (_pendingFlip) {
      _pendingFlip = false;
      card.playFlip();
    }
  }

  /// 卡组顶公开的 3D 翻面（卡背 → 卡面 280ms）。
  void playDeckTopFlip() {
    final card = _revealCard;
    if (card == null) {
      _pendingFlip = true;
      return;
    }
    card.playFlip();
  }

  /// 牌堆自身洗切动效（实现见 [PileEffects.playShuffle]）。
  static const int shuffleCards = PileEffects.shuffleCards;
  static const double shuffleDuration = PileEffects.shuffleDuration;

  Future<void> playShuffle() {
    if (_count <= 0) return Future<void>.value();
    return _effects.playShuffle(slot.center, cardCount: _count);
  }

  /// 卡组顶下压：280ms 压顶脉冲（实现见 [PileEffects.playDeckTopPulse]）。
  void playDeckTopPulse() => _effects.playDeckTopPulse(slot.center);

  void setSelectable(bool value) => _topCard.selectable = value;
  void setSelected(bool value) => _topCard.selected = value;
  void setHovered(bool value) => _topCard.hovered = value;
  void setAlert(bool value) => _topCard.alert = value;
  void setChainSequence(int? sequence, {ChainFailure? failure}) {
    _topCard.chainFailure = failure;
    _topCard.chainSequence = sequence;
  }

  /// 射线拾取顶牌的距离（空堆/无顶牌返回 null）。
  double? hitDistance(Ray3D ray) =>
      _count > 0 ? _topCard.rayDistance(ray) : null;

  /// 清空牌堆显示（新对局/离房）。
  void clear() {
    _pendingFlip = false;
    _revealCard?.removeFromParent();
    _revealCard = null;
    applyState(count: 0);
  }

  @override
  void onHotReload() {
    super.onHotReload();
    _countBadge.reload();
  }
}
