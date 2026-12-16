import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../models/field_layout.dart';
import '../../util/card_texture_cache.dart';
import '../../util/raycast_3d.dart';
import '../../util/tween_3d.dart';
import '../../vfx/vfx_runtime.dart';
import '../card/card_badges.dart';
import '../card/card_component.dart';
import '../texture_plane_component.dart';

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
  PileComponent({required this.slot, required this.myController, this.runtime})
    : super(position: Field3DLayout.cardCenter(slot)) {
    final faceOpponent = !slot.slotKeys.first.startsWith('${myController}_');
    rotation.setFrom(
      Quaternion.euler(
        Field3DLayout.orientedCardYaw(
          0,
          isMonsterZone: false,
          faceOpponent: faceOpponent,
        ),
        0,
        0,
      ),
    );
    _topCard = CardComponent(code: 0, faceDown: true)..opacity = 0;
    add(_topCard);
    add(_countBadge);
  }

  final ZoneSlot3D slot;
  final int myController;
  final VfxRuntime? runtime;

  late final CardComponent _topCard;
  CardComponent? _revealCard;
  bool _pendingFlip = false;
  int _count = 0;

  final TexturePlaneComponent _countBadge = TexturePlaneComponent(
    size: Vector2(CardBadges.countW, CardBadges.countH),
    position: Vector3(
      Field3DLayout.cardW / 2 - CardBadges.countW / 2 - 0.02,
      0.004,
      Field3DLayout.cardH / 2 - CardBadges.countH / 2 - 0.02,
    ),
  );

  final UnlitMaterial _stackMaterial = UnlitMaterial(
    albedoColor: const ui.Color(0xFFFFFFFF),
  );
  final List<MeshComponent> _stackSlabs = [];
  bool _backTextureRequested = false;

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
    CardTextureCache.instance.cardBack().then((texture) {
      _stackMaterial.albedoTexture = texture;
    });
  }

  void _syncCount(int count) {
    if (count <= 0) {
      _countBadge.hide();
      return;
    }
    _countBadge.show(() => CardBadges.count(count));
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

  /// 牌堆自身洗切动效：上下两摞卡背分开、交叉落下、尾段淡出 + 起手粒子。
  ///
  /// 牌堆自己拥有切洗演出，不依赖外部 ShuffleVfx 之类的转发组件；
  /// 跨区回卡组飞牌仍由 ZoneGridComponent 的联动动效负责。
  static const int shuffleCards = 6;
  static const double shuffleDuration = 0.55;

  Future<void> playShuffle() async {
    final vfx = runtime;
    if (vfx == null) return;
    final back = await CardTextureCache.instance.cardBack();
    final mats = <UnlitMaterial>[];
    final plates = <MeshComponent>[];
    final starts = <Vector3>[];
    final at = slot.center;
    for (var i = 0; i < shuffleCards; i++) {
      final mat = UnlitMaterial(albedoTexture: back);
      mats.add(mat);
      final base = at + Vector3(0, 0.045 + 0.006 * i, 0);
      final plate = MeshComponent(
        mesh: PlaneMesh(size: Vector2(0.62, 0.90), material: mat),
        position: base,
      );
      vfx.spawnTransient(plate, ttl: shuffleDuration + 0.08);
      plates.add(plate);
      starts.add(base);
    }
    vfx.tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: shuffleDuration,
        apply: (t) {
          final split = (t / 0.4).clamp(0.0, 1.0);
          final cross = ((t - 0.4) / 0.6).clamp(0.0, 1.0);
          for (var i = 0; i < plates.length; i++) {
            final plate = plates[i];
            final dir = i.isEven ? -1.0 : 1.0;
            final dz = dir * 0.12 * split - dir * 0.26 * cross;
            final lift =
                math.sin(split * math.pi) * 0.035 +
                math.sin(cross * math.pi) * 0.10 * (i.isEven ? 1.0 : 0.75);
            plate.position.setFrom(starts[i] + Vector3(0, lift, dz));
            plate.rotation.setFrom(
              Quaternion.euler(0, dir * 0.16 * math.sin(t * math.pi), 0),
            );
          }
          if (t > 0.78) {
            final a = 1 - (t - 0.78) / 0.22;
            for (final mat in mats) {
              mat.albedoColor = const ui.Color(0xFFFFFFFF).withValues(alpha: a);
            }
          }
        },
      ),
    );
    vfx.particles.burst(
      origin: at + Vector3(0, 0.16, 0),
      color: const ui.Color(0xFF9FE8FF),
      count: 14,
      speed: 1.6,
      life: 0.6,
    );
  }

  /// 卡组顶下压：**280ms** 压顶脉冲（「卡组顶 280 ms」）。
  /// 牌堆自身表现：亮片平铺在牌堆顶，先亮起再压暗并轻微下压。
  void playDeckTopPulse() {
    final vfx = runtime;
    if (vfx == null) return;
    final at = slot.center;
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
  }

  void setSelectable(bool value) => _topCard.selectable = value;
  void setHovered(bool value) => _topCard.hovered = value;
  void setAlert(bool value) => _topCard.alert = value;
  void setChainSequence(int? sequence, {bool negated = false}) {
    _topCard.chainNegated = negated;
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

  void onHotReload() {
    super.onHotReload();
    _countBadge.reload();
  }
}
