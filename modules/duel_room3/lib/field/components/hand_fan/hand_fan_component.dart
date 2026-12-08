import 'dart:math' as math;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';

import '../../util/raycast_3d.dart';
import '../card/card_component.dart';
import 'hand_fan_geometry.dart';

/// 3D 手牌扇形（设计稿 648:253「C/HandFan/Front · 6 张」）。
///
/// 为什么每张卡要错开一点深度：flame_3d 的 RenderContext3D.flush() 把所有
/// 待绘制对象按到相机的距离从远到近排序再画，也就是「最近的压在最上层」。
/// 手牌扇形天然中间最高，中间那张永远最近，于是永远中间压两边，与设计稿的
/// 「右压左」相反；priority 与加入顺序都不参与这个排序。
///
/// 解法是给每张卡沿 HUD 局部 +Z（指向相机）拉开一点深度（下标越大越近），
/// 再把它的位置与尺寸按同一条视线等比缩放回去——屏幕上的位置与大小完全
/// 不变，但排序变成下标顺序，最右那张压在最上层。几何与补偿系数统一由
/// [HandFanDepth] 给出：总深度跨度按张数均分，牌再多也不会把卡推到相机
/// 附近，因此**任意张数都是同一把等尺寸扇形**。
///
/// 每张卡仍是独立的 3D 四边形：可单独点击（射线按各自深度平面做旋转矩形
/// 判定）、可单独高亮/上浮，重排时逐卡做位姿插值。
class HandFanComponent extends Component3D {
  HandFanComponent({
    required List<int> codes,
    required this.worldPerDesignPx,
    required this.selfSide,
    this.layFlat = false,
    super.position,
  }) : _codes = List<int>.of(codes) {
    // 构造时就建好卡实体，`codes` 非空也能直接上屏；否则要等第一次
    // `setCodes`（内容还得不同）才会补，容易误以为扇形是空的。
    _syncEntries();
  }

  /// 是否平铺（躺在桌面上）而不是竖立。
  ///
  /// 相机是俯视机位（约 64 度），竖直的卡面几乎是**侧着**被看到的，屏幕上
  /// 只剩一条细缝——所以手牌必须平铺，才能读到卡面。平铺后深度错层改成
  /// 沿局部 +Z 的极小位移（旋转后 = 世界 +Y 的几毫米），只用来决定绘制
  /// 顺序，肉眼看不出来。
  final bool layFlat;

  /// 1 设计 px 对应多少世界单位。
  final double worldPerDesignPx;

  /// 己方（可点）还是对方（只露卡背、镜像）。
  final bool selfSide;

  /// 手牌点击回调：(下标, 卡号)。
  void Function(int sequence, int code)? onCardTap;

  /// 平铺模式下整把扇形的总抬升（世界单位）：几毫米，只用于排序。
  static const double _flatStagger = 0.012;

  List<int> _codes;

  /// 当前手牌（只读）。
  List<int> get codes => List<int>.unmodifiable(_codes);

  /// 本侧规格：对方恒用卡背版；己方按张数在 HandFanProfile.selfBase 上换
  /// 步进/间距/下沉，弧线统一走 648:253。
  HandFanProfile get profile =>
      HandFanProfile.forCount(_codes.length, self: selfSide);

  /// 实例盒尺寸（设计 px）。
  double get boxW =>
      selfSide ? HandFanProfile.selfBase.boxW : HandFanProfile.oppSide.boxW;
  double get boxH =>
      selfSide ? HandFanProfile.selfBase.boxH : HandFanProfile.oppSide.boxH;

  final List<_FanEntry> _entries = [];

  int _nextId = 0;

  /// 稳定身份 → 起/止位姿（设计 px，相对实例盒左上角）。
  final Map<int, HandFanPose> _from = {};
  final Map<int, HandFanPose> _to = {};

  double _t = 1;

  /// 手牌洗牌抖动的进度；1 = 结束。
  double _shuffleT = 1;

  /// 洗牌抖动时长。
  static const double _shuffleDuration = 0.28;

  Set<int> _lifted = const {};
  final Set<int> _entering = {};

  // ─────────────── 数据 ───────────────

  void setCodes(List<int> codes) {
    if (_sameCodes(codes, _codes)) return;
    // 手牌洗切：服务端 MSG_SHUFFLE_HAND 会下发新的 selfHand 顺序。
    // 如果只是同一批卡换序，按「卡身份」重排实体，让它们在扇形里真的
    // 换位置；下标仍与新顺序一一对应，点击/连锁/选择不会错位。
    if (_tryReorder(codes)) return;
    _codes = List<int>.of(codes);
    _syncEntries();
    _relayout(animate: true);
  }

  /// 同一批卡只换顺序时，把现有实体按新顺序重排。
  ///
  /// 只有长度相同、卡号多重集完全一致才走这里；增删牌仍走原来的
  /// 按位置复用路径，避免抽牌/出牌时重建整把扇形。
  bool _tryReorder(List<int> codes) {
    if (codes.length != _entries.length) return false;
    final remaining = <int, int>{};
    for (final code in codes) {
      remaining[code] = (remaining[code] ?? 0) + 1;
    }
    for (final entry in _entries) {
      final left = remaining[entry.code];
      if (left == null || left == 0) return false;
      remaining[entry.code] = left - 1;
    }
    if (remaining.values.any((count) => count != 0)) return false;

    final byCode = <int, List<_FanEntry>>{};
    for (final entry in _entries) {
      byCode.putIfAbsent(entry.code, () => []).add(entry);
    }
    final reordered = <_FanEntry>[];
    for (final code in codes) {
      reordered.add(byCode[code]!.removeLast());
    }
    _entries
      ..clear()
      ..addAll(reordered);
    _codes = List<int>.of(codes);
    _lifted = const {};
    _relayout(animate: true);
    return true;
  }

  /// 手牌洗牌演出：卡面做一次错峰左右抖动，**不改变下标与 `_codes` 的顺序**。
  ///
  /// 这一点很关键：手牌点击、`onCardTap(sequence, code)` 和连锁角标都按
  /// 扇形下标工作；如果这里真的 shuffle `_entries`，视觉顺序就会和
  /// 服务端 `selfHand` 下标错位，点击会派给错误的卡。因此只做视觉抖动。
  void playShuffle() {
    if (_entries.length < 2) return;
    _shuffleT = 0;
  }

  /// 手牌连锁角标：手牌下标 → 连锁序号（1 起），空 Map 表示全清。
  ///
  /// 手上发动的卡同样在连锁链上（room1 的 hand.dart 就有 chainOrderByIndex），
  /// 角标画在卡片左上角。这里直接写给 CardComponent，内容不变时其 setter
  /// 会短路，不会重复烘贴图。
  void setChainOrders(
    Map<int, int> orders, {
    Map<int, bool> negated = const {},
  }) {
    for (var i = 0; i < _entries.length; i++) {
      _entries[i].card.chainNegated = negated[i] ?? false;
      _entries[i].card.chainSequence = orders[i];
    }
  }

  void setSelection(Set<int> sequences) {
    if (_sameSet(sequences, _lifted)) return;
    _lifted = Set<int>.of(sequences);
    _relayout(animate: true);
  }

  /// 按**下标**同步手牌：张数变化只增删尾部，不重建中间那几张。
  ///
  /// 旧实现按「卡号」配对，减一张时后面的卡号整体前移，等于把大半把扇形
  /// 拆了重建——每张卡都会重新取纹理/重建网格，实机上会闪一下（甚至花屏）。
  /// 现在同一位置永远复用同一个 CardComponent，只换卡面。
  void _syncEntries() {
    while (_entries.length > _codes.length) {
      final e = _entries.removeLast();
      _from.remove(e.id);
      _to.remove(e.id);
      _entering.remove(e.id);
      e.card.removeFromParent();
    }
    for (var i = 0; i < _codes.length; i++) {
      final code = _codes[i];
      if (i < _entries.length) {
        final e = _entries[i];
        if (e.code != code) {
          e.code = code;
          e.card.setFace(code: code, faceDown: !selfSide);
        }
        continue;
      }
      final entry = _FanEntry(id: _nextId++, code: code, faceDown: !selfSide);
      // 命中判定与派发都收在卡里；这里只负责把卡翻成手牌下标。
      _entries.add(entry);
    }
  }

  void _relayout({bool animate = true}) {
    final p = profile;
    final n = _codes.length;
    for (var i = 0; i < _entries.length; i++) {
      final e = _entries[i];
      final design = p.poseAt(
        i,
        n,
        lifted: _lifted.contains(i),
        mirrored: !selfSide,
      );
      final pose = HandFanPose(
        centerX: design.centerX,
        top: design.top,
        angle: design.angle,
        width: design.width,
        height: design.height,
      );
      _to[e.id] = pose;
      _from[e.id] = animate ? (_currentPose(e.id) ?? pose) : pose;
    }
    _t = animate ? 0 : 1;
    _commit();
  }

  HandFanPose? _currentPose(int id) {
    final to = _to[id];
    if (to == null) return null;
    final from = _from[id];
    if (from == null) return to;
    return HandFanPose.lerp(from, to, _t);
  }

  @override
  Future<void> onLoad() async {
    _relayout(animate: false);
    for (final e in _entries) {
      await add(e.card);
    }
  }

  /// 新抽到的卡：建卡并挂进组件树。
  void _ensureMounted() {
    for (final e in _entries) {
      if (!e.card.isMounted) add(e.card);
    }
  }

  /// Flutter 热重载：扇形几何（步进/间距/弧度）是纯计算，但位姿只在
  /// 手牌变化时重算——改常量后需要主动重排一次（不做动画，直接到位）。
  @override
  void onHotReload() {
    super.onHotReload();
    _relayout(animate: false);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_t < 1) {
      _t = (_t + dt * 1000 / HandFanProfile.rearrangeDuration.inMilliseconds)
          .clamp(0.0, 1.0);
    }
    if (_shuffleT < 1) {
      _shuffleT = (_shuffleT + dt / _shuffleDuration).clamp(0.0, 1.0);
    }
    // 深度补偿依赖组件自身在 HUD 平面上的位置，而它由 _relayoutHud 每帧
    // 按相机/画幅重算，所以卡位姿也要每帧同步（state setter 有 dirty
    // 判断，不会重复烘焙纹理）。
    _commit();
    if (_t >= 1) _entering.clear();
  }

  /// 洗牌抖动的横向偏移：两端为 0，中间错峰摆动。
  double _shuffleOffset(int index) {
    if (_shuffleT >= 1) return 0;
    final envelope = math.sin(_shuffleT * math.pi);
    return math.sin(_shuffleT * math.pi * 4 + index * 1.3) * envelope * 0.10;
  }

  /// 把当前（插值后的）位姿写进 3D 卡面。
  void _commit() {
    _ensureMounted();
    final n = _entries.length;
    for (var i = 0; i < n; i++) {
      final e = _entries[i];
      final pose = _currentPose(e.id);
      if (pose == null) continue;
      final lx =
          (pose.centerX - boxW / 2) * worldPerDesignPx + _shuffleOffset(i);
      final ly = (boxH / 2 - pose.top - pose.height / 2) * worldPerDesignPx;
      final sx = pose.width * worldPerDesignPx;
      final sy = pose.height * worldPerDesignPx;
      // 沿 HUD 局部 +Z（指向相机）错开深度：下标越大越近、越晚绘制，
      // 层序即设计稿的「右压左」。位置/尺寸按 [HandFanDepth] 等比补偿，
      // 屏幕上的位置与大小完全不变（见类文档）。
      // 位置补偿必须连同「组件自身在 HUD 平面上的位置」一起算：手牌盒
      // 贴画面底部，只补卡相对扇心的偏移会让后面的卡被透视越推越下、
      // 末几张直接裁出屏幕。
      // 平铺模式：卡面躺在桌面上，深度错层只是几毫米的抬升（决定绘制
      // 顺序），不做透视补偿——平铺平面上的横向位移不改变屏幕尺寸。
      if (layFlat) {
        final dz = n > 1 ? i / (n - 1) * _flatStagger : 0.0;
        e.card
          ..position = Vector3(lx, ly, dz)
          ..rotation = NotifyingQuaternion.euler(0, 0, pose.angle)
          ..setSize(sx, sy)
          ..opacity = _entering.contains(e.id) ? _t : 1;
        continue;
      }
      final dz = HandFanDepth.at(i, n);
      final k = HandFanDepth.scale(i, n);
      e.card
        ..position = Vector3(
          HandFanDepth.localOffset(lx, i, n, parentOffset: position.x),
          HandFanDepth.localOffset(ly, i, n, parentOffset: position.y),
          dz,
        )
        ..rotation = NotifyingQuaternion.euler(0, 0, pose.angle)
        ..setSize(sx * k, sy * k)
        ..opacity = _entering.contains(e.id) ? _t : 1;
    }
  }

  // ─────────────── 拾取 ───────────────

  /// 射线命中的手牌下标（卡号列表下标）；未命中返回 null。
  ///
  /// 纯查询：几何判定由每张 [CardComponent] 自己做（它知道自己的世界矩阵，
  /// 含扇形变换与深度补偿），这里只决定**从谁开始问**——最右的最后绘制、
  /// 压在最上层，所以倒着测，第一个命中的就是看得见的那张。
  ///
  /// 对方手牌同样可点：卡面虽然只画卡背，点击仍要能弹检查器，
  /// 所以这里不区分 selfSide。
  int? hitTest(Ray3D ray) {
    for (var i = _entries.length - 1; i >= 0; i--) {
      if (_entries[i].card.hitTest(ray)) return i;
    }
    return null;
  }

  /// 点一下：命中的卡自己派发 [CardComponent.onTap]，返回手牌下标。
  ///
  /// 派发不再由扇形代劳：卡命中后回调 [_handleCardTap]，由它翻成
  /// 「下标 + 卡号」再交给 [onCardTap]。返回 null 表示没点到牌。
  int? tapAt(Ray3D ray) {
    for (var i = _entries.length - 1; i >= 0; i--) {
      final card = _entries[i].card;
      if (!card.hitTest(ray)) continue;
      onCardTap?.call(i, card.code);
      return i;
    }
    return null;
  }

  int get cardCount => _entries.length;

  Vector3? cardCenter(int index) {
    if (index < 0 || index >= _entries.length) return null;
    return _entries[index].card.position.clone();
  }

  static bool _sameCodes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameSet(Set<int> a, Set<int> b) {
    if (a.length != b.length) return false;
    for (final v in a) {
      if (!b.contains(v)) return false;
    }
    return true;
  }
}

class _FanEntry {
  _FanEntry({required this.id, required this.code, required bool faceDown})
    : card = CardComponent(code: code, faceDown: faceDown, upright: true);

  final int id;
  int code;
  final CardComponent card;
}
