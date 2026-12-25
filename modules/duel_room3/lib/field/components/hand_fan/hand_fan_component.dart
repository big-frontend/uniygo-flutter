import 'dart:math' as math;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';

import '../../util/raycast_3d.dart';
import '../../models/field_layout.dart';
import 'hand_fan_entry.dart';
import 'hand_fan_geometry.dart';
import 'package:biz/duel/states/duel_chain_state.dart';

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
    this.spread = false,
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
  double worldPerDesignPx;

  /// 己方（可点）还是对方（只露卡背、镜像）。
  final bool selfSide;

  /// 展开排布：卡心间距 = 卡宽 + 6，相邻卡不再互相遮住效果文字。
  /// 设计稿的 54.4 叠法只保留给 [HandFanProfile.forCount]（测试/回退）。
  final bool spread;

  /// 手牌点击回调：(下标, 卡号)。
  void Function(int sequence, int code)? onCardTap;

  /// 平铺模式下整把扇形的总抬升（世界单位）：几毫米，只用于排序。
  static const double _flatStagger = Field3DLayout.handStagger;

  /// 悬停卡片向前抬升，保证重叠手牌中的卡面可完整阅读。
  static const double _hoverLift = 0.48;

  /// 悬停那张的宽高放大系数（1.32 = 放大 32%）。
  static const double _hoverScale = 1.32;

  /// 悬停时左右相邻牌各自向外让开的距离（世界单位）。
  static const double _hoverNeighborShift = 0.15;

  /// 点击按压反馈的总时长（1 → 0.94 → 1）。
  static const Duration pressDuration = Duration(milliseconds: 110);

  /// 按压最深处比原尺寸小多少（1 − 0.06 = 0.94）。
  static const double _pressDepth = 0.06;

  List<int> _codes;
  int? _hoveredIndex;

  /// 手牌下标 → 按压进度（0..1，到 1 就移除）。没在做按压的下标不在表里，
  /// 所以「表里有没有这个下标」就是按压态的唯一事实来源。
  /// 按压进度（下标 → 0..1）。可空存储 + 懒初始化：热重载新增字段时老实例
  /// 上这个字段是 null，直接 `.containsKey` 会 NPE，整个扇形更新会断。
  Map<int, double>? _pressState;

  Map<int, double> get _pressT => _pressState ??= <int, double>{};

  /// 当前手牌（只读）。
  List<int> get codes => List<int>.unmodifiable(_codes);

  HandFanProfile get profile => layFlat
      ? HandFanProfile.table(_codes.length, self: selfSide)
      : spread && selfSide
      ? HandFanProfile.selfSpread(_codes.length)
      : HandFanProfile.forCount(_codes.length, self: selfSide);

  /// 实例盒尺寸（设计 px）。
  double get boxW => profile.boxW;
  double get boxH => profile.boxH;

  final List<HandFanEntry> _entries = [];

  int _nextId = 0;

  /// 稳定身份 → 起/止位姿（设计 px，相对实例盒左上角）。
  final Map<int, HandFanPose> _from = {};
  final Map<int, HandFanPose> _to = {};

  double _t = 1;

  /// 洗牌交换动画：两张卡沿弧线互换位置（左右交换）。
  static const double _swapDuration = 0.52;
  static const double _swapLiftPx = 40;
  double _swapT = 1;
  final Map<int, HandFanPose> _swapFrom = {};

  Set<int> _lifted = const {};
  final Set<int> _entering = {};

  // ─────────────── 数据 ───────────────

  void setCodes(List<int> codes) {
    if (_sameCodes(codes, _codes)) return;
    _concealed.removeWhere((i) => i >= codes.length);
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

    final byCode = <int, List<HandFanEntry>>{};
    for (final entry in _entries) {
      byCode.putIfAbsent(entry.code, () => []).add(entry);
    }
    final reordered = <HandFanEntry>[];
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

  /// 手牌洗牌演出：**相邻两张卡沿弧线互换位置**（左右交换），不是原地抖。
  ///
  /// 只换「目标位姿」而不重排 `_entries`：手牌点击、`onCardTap(sequence, code)`
  /// 和连锁角标都按扇形下标（= 服务端 selfHand 下标）工作，重排会让点击
  /// 派给错误的卡。视觉上交换后，下一次重排/发牌会自然回到下标顺序。
  void playShuffle() {
    if (_entries.length < 2) return;
    // 从当前位姿起步（可能正处在重排动画中间）。
    _swapFrom
      ..clear()
      ..addAll({
        for (final e in _entries) e.id: _currentPose(e.id) ?? _to[e.id]!,
      });
    // 相邻两张交换目标位姿：0↔1、2↔3……
    final ids = [for (final e in _entries) e.id];
    for (var i = 0; i + 1 < ids.length; i += 2) {
      final a = _to[ids[i]]!;
      final b = _to[ids[i + 1]]!;
      _to[ids[i]] = b;
      _to[ids[i + 1]] = a;
    }
    _t = 1; // 交换期间以 _to 为基准，不再跑重排插值
    _swapT = 0;
  }

  /// 手牌连锁角标：手牌下标 → 连锁序号（1 起），空 Map 表示全清。
  ///
  /// 手上发动的卡同样在连锁链上（room1 的 hand.dart 就有 chainOrderByIndex），
  /// 角标画在卡片左上角。这里直接写给 CardComponent，内容不变时其 setter
  /// 会短路，不会重复烘贴图。
  void setChainOrders(
    Map<int, int> orders, {
    Map<int, ChainFailure> failure = const {},
  }) {
    for (var i = 0; i < _entries.length; i++) {
      _entries[i].card.chainFailure = failure[i];
      _entries[i].card.chainSequence = orders[i];
    }
  }

  void dimUnselectable(Set<int> candidates, {required bool active}) {
    for (var i = 0; i < _entries.length; i++) {
      _entries[i].card.dimmed = active && !candidates.contains(i);
    }
  }

  void setSelection(Set<int> sequences) {
    if (_sameSet(sequences, _lifted)) return;
    _lifted = Set<int>.of(sequences);
    _relayout(animate: true);
  }

  /// 鼠标悬停的手牌下标（null = 无）。悬停时抬卡 + 边框提亮，和「可选中」
  /// 的青色描边区分开。
  /// 抽牌飞行期间被「暂时藏起来」的手牌下标。
  ///
  /// 手牌内容在 board 上随 MSG_DRAW 立刻更新，飞牌动画还在空中；不藏的话
  /// 扇形里会先冒出一张卡、空中又飞一张，读起来像抽了两张（room1 的
  /// room1 的 HandFanComponent 用 concealTrailing/reveal 解决同一个问题）。
  final Set<int> _concealed = <int>{};

  /// 藏住这些下标（飞行中的落点槽位）。
  void conceal(Iterable<int> sequences) {
    var changed = false;
    for (final i in sequences) {
      if (i < 0 || i >= _entries.length) continue;
      if (_concealed.add(i)) changed = true;
    }
    if (changed) _commit();
  }

  /// 飞牌落地：揭示这一张（重复调用安全）。
  void reveal(int sequence) {
    if (_concealed.remove(sequence)) _commit();
  }

  /// 兜底全揭示：飞行事件被合并/丢弃时不该让手牌永久隐形。
  void revealAllConcealed() {
    if (_concealed.isEmpty) return;
    _concealed.clear();
    _commit();
  }

  void setHover(int? index) {
    if (index == _hoveredIndex) return;
    _hoveredIndex = index;
    _relayout(animate: true);
  }

  /// 当前悬停的手牌下标（测试 / 调试用）。
  int? get hoveredIndex => _hoveredIndex;

  /// 点下某张手牌：给一次快速按压反馈（1 → 0.94 → 1，总时长
  /// [pressDuration]）。按下即反馈，不等服务端回包——3D 场地没有原生的
  /// 「按下」视觉状态，只靠点击后弹菜单会显得迟钝。
  ///
  /// 幂等：按压还没播完时重复调用（双击、拖动过程中的重复 down）不会重启动
  /// 画——否则连点会一直卡在「按下去」那一帧，看起来像卡死。越界下标直接
  /// 忽略：手牌张数变化期间，调用方手里的下标可能已经过期。
  void press(int index) {
    if (index < 0 || index >= _entries.length) return;
    if (_pressT.containsKey(index)) return;
    _pressT[index] = 0;
  }

  /// 按压曲线：进度 [progress]（0..1）对应的缩放系数（1 → 0.94 → 1）。
  ///
  /// 前半段按下、后半段弹回，两段都走线性——短促的一下，读起来是「按下去
  /// 又弹回来」，而不是缓慢的呼吸。两端恒为 1，所以按完不会在卡上留残影。
  static double pressScaleFor(double progress) {
    if (progress <= 0 || progress >= 1) return 1;
    final k = progress < 0.5 ? progress * 2 : (1 - progress) * 2;
    return 1 - _pressDepth * k;
  }

  /// 正在做按压反馈的手牌下标（测试 / 调试用）。
  Set<int> get pressedSequences => Set<int>.of(_pressT.keys);

  /// 某张手牌的按压进度（0 = 没在按压，0..1 = 进行中）；越界返回 0。
  ///
  /// 测试用它断言「重复调用不重启」：进度不会被抹回 0。
  double pressProgress(int index) => _pressT[index] ?? 0.0;

  /// 可点选手牌：与场上卡同款青色描边。
  ///
  /// 就地选择（[SelectPromptMode.inline]）时，可选的牌常常全在手牌里：
  /// 旧实现只把卡「微微抬起」（[setSelection]），在俯视机位下几乎看不出来，
  /// 玩家会以为没有提示、没有菜单。这里复用 CardComponent.selectable，
  /// 让「这些手牌可以点」这件事和场上卡一样明确。
  void setSelectable(Set<int> sequences) {
    for (var i = 0; i < _entries.length; i++) {
      _entries[i].card.selectable = sequences.contains(i);
    }
  }

  /// 手牌已选中/已勾选态：比可选中更亮的描边高亮。
  void setSelected(Set<int> sequences) {
    for (var i = 0; i < _entries.length; i++) {
      _entries[i].card.selected = sequences.contains(i);
    }
  }

  /// 当前带青色描边的手牌下标（测试 / 调试用）。
  Set<int> get selectableSequences => {
    for (var i = 0; i < _entries.length; i++)
      if (_entries[i].card.selectable) i,
  };

  /// 当前已选中/已勾选描边的手牌下标（测试/调试用）。
  Set<int> get selectedSequences => {
    for (var i = 0; i < _entries.length; i++)
      if (_entries[i].card.selected) i,
  };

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
      final entry = HandFanEntry(
        id: _nextId++,
        code: code,
        faceDown: !selfSide,
      );
      // 命中判定与派发都收在卡里；这里只负责把卡翻成手牌下标。
      _entries.add(entry);
    }
    // 牌数变少时把落到界外的按压态一并清掉：否则下次同一位置来了新卡，
    // 会冒出一个莫名其妙的按压（旧下标属于已经打出去的那张牌）。
    _pressT.removeWhere((index, _) => index >= _entries.length);
  }

  void _relayout({bool animate = true}) {
    final p = profile;
    final n = _codes.length;
    // 悬停「让位」：悬停那张额外抬升 + 放大，左右相邻各向外让开一点。
    // 只改**目标位姿**（_to），插值仍然只走 _from/_to 那一套补间——所以
    // 悬停从一张挪到另一张时，抬升/放大/让位都是平滑过渡，不会瞬移。
    // 世界单位先折成设计 px：位姿的其余部分全是设计 px。
    final wpp = worldPerDesignPx > 0 ? worldPerDesignPx : 1.0;
    final hoverLiftPx = _hoverLift / wpp;
    final neighborShiftPx = _hoverNeighborShift / wpp;
    // 对方手牌是镜像的：下标 +1 在屏幕上落在左边，让位方向也要反过来。
    final mirror = selfSide ? 1.0 : -1.0;
    final hoverIndex = _hoveredIndex;
    for (var i = 0; i < _entries.length; i++) {
      final e = _entries[i];
      final hovered = hoverIndex == i;
      e.card.hovered = hovered;
      final design = p.poseAt(
        i,
        n,
        lifted: _lifted.contains(i) || hovered,
        mirrored: !selfSide,
      );
      var centerX = design.centerX;
      if (!hovered && hoverIndex != null) {
        if (i == hoverIndex - 1) {
          centerX -= neighborShiftPx * mirror;
        } else if (i == hoverIndex + 1) {
          centerX += neighborShiftPx * mirror;
        }
      }
      final pose = HandFanPose(
        centerX: centerX,
        top: design.top - (hovered ? hoverLiftPx : 0.0),
        angle: design.angle,
        width: design.width * (hovered ? _hoverScale : 1.0),
        height: design.height * (hovered ? _hoverScale : 1.0),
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
      if (e.card.parent == null) add(e.card);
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
    if (_swapT < 1) {
      _swapT = (_swapT + dt / _swapDuration).clamp(0.0, 1.0);
      if (_swapT >= 1) _swapFrom.clear();
    }
    if (_pressT.isNotEmpty) {
      // 按压反馈：按下再弹回，一条线性进度就够（总时长 [pressDuration]）。
      final step = dt * 1000 / pressDuration.inMilliseconds;
      _pressT.updateAll((_, t) => math.min(1.0, t + step));
      _pressT.removeWhere((_, t) => t >= 1);
    }
    // 深度补偿依赖组件自身在 HUD 平面上的位置，而它由 _relayoutHud 每帧
    // 按相机/画幅重算，所以卡位姿也要每帧同步（state setter 有 dirty
    // 判断，不会重复烘焙纹理）。
    _commit();
    if (_t >= 1) _entering.clear();
  }

  /// 洗牌交换中的位姿：从旧位姿插值到交换后的位姿，并在中途抬起（弧线）。
  HandFanPose? _poseFor(int id) {
    final from = _swapFrom[id];
    final to = _to[id];
    if (_swapT < 1 && from != null && to != null) {
      // smoothstep：两端慢、中间快，读起来像「抽出来再插回去」。
      final k = 0.5 - 0.5 * math.cos(_swapT * math.pi);
      final base = HandFanPose.lerp(from, to, k);
      final lift = math.sin(_swapT * math.pi) * _swapLiftPx;
      return HandFanPose(
        centerX: base.centerX,
        top: base.top - lift,
        angle: base.angle,
        width: base.width,
        height: base.height,
      );
    }
    return _currentPose(id);
  }

  /// 把当前（插值后的）位姿写进 3D 卡面。
  void _commit() {
    _ensureMounted();
    final n = _entries.length;
    for (var i = 0; i < n; i++) {
      final e = _entries[i];
      final pose = _poseFor(e.id);
      if (pose == null) continue;
      // 按压反馈只缩卡本身（绕卡心），位姿/朝向不动。
      final pressScale = pressScaleFor(_pressT[i] ?? 1.0);
      final lx = (pose.centerX - boxW / 2) * worldPerDesignPx;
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
        final dz =
            (n > 1 ? i / (n - 1) * _flatStagger : 0.0) +
            (i == _hoveredIndex ? .16 : 0);
        e.card
          ..position = Vector3(lx, ly, dz)
          ..rotation = NotifyingQuaternion.euler(0, 0, pose.angle)
          ..setSize(sx * pressScale, sy * pressScale)
          ..opacity = _concealed.contains(i)
              ? 0
              : (_entering.contains(e.id) ? _t : 1);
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
        ..setSize(sx * k * pressScale, sy * k * pressScale)
        ..opacity = _concealed.contains(i)
            ? 0
            : (_entering.contains(e.id) ? _t : 1);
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
      if (_concealed.contains(i)) continue;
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
      if (_concealed.contains(i)) continue;
      final card = _entries[i].card;
      if (!card.hitTest(ray)) continue;
      onCardTap?.call(i, card.code);
      return i;
    }
    return null;
  }

  int get cardCount => _entries.length;

  /// 第 [index] 张当前提交的卡面尺寸（设计 px，不含按压缩放）；测试/调试用。
  Vector2 cardSize(int index) {
    if (index < 0 || index >= _entries.length) return Vector2.zero();
    final pose = _poseFor(_entries[index].id);
    if (pose == null) return Vector2.zero();
    return Vector2(pose.width, pose.height);
  }

  /// 第 [index] 张卡四个角的世界坐标（操作菜单定位用）。
  ///
  /// 位姿 = 组件位姿 ×（卡心 + 绕 Z 旋转的角点）；平铺 / 相机平面两种布局
  /// 都成立，调用方只做投影取包围盒，不需要知道布局细节。
  List<Vector3>? cardWorldCorners(int index) {
    if (index < 0 || index >= _entries.length) return null;
    final pose = _poseFor(_entries[index].id);
    final center = cardCenter(index);
    if (pose == null || center == null) return null;
    final hw = pose.width * worldPerDesignPx / 2;
    final hh = pose.height * worldPerDesignPx / 2;
    final cosA = math.cos(pose.angle);
    final sinA = math.sin(pose.angle);
    Vector3 corner(double x, double y) {
      final rx = x * cosA - y * sinA;
      final ry = x * sinA + y * cosA;
      return position + rotation.rotated(center + Vector3(rx, ry, 0));
    }

    return [corner(-hw, -hh), corner(hw, -hh), corner(hw, hh), corner(-hw, hh)];
  }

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
