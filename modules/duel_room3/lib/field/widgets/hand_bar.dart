import 'dart:math' as math;

import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';

import '../../theme/hud_theme.dart';
import '../models/hand_fan_spec.dart';

/// MDPro3 风格己方手牌横排：底部扇形微展开，选中卡上浮，
/// 点卡 → 详情/动作；就地选择中高亮可选手牌。
///
/// 进出手牌（抽牌 / 出牌 / 弃牌 / 切洗）时按设计稿《03 动效时间轴》
/// 第 09 行做 320ms 扇形重排：卡数变化只让**已有卡滑动**到新位置，
/// 不会因为按下标换 key 而「卡图错位后瞬移」。
class HandBar extends StatefulWidget {
  const HandBar({
    super.key,
    required this.cards,
    required this.selectedSequence,
    required this.selectableSequences,
    required this.checkedSequences,
    required this.onCardTap,
    this.scale = 1.0,
  });

  /// 手牌卡号列表（selfHand）。
  final List<int> cards;

  /// 设计 px → 逻辑 px 的缩放系数（`s = 屏高 / 900`，与 [DuelHudLayer] 同源）。
  ///
  /// 本组件内部几何全部按设计稿画布给（[HandFanSpec]），**排列计算保持
  /// 设计单位**，只在落 [Positioned] 时乘 s——这样扇形夹角（无因次）不受
  /// 缩放影响，弧高与间距跟着等比收。
  final double scale;

  /// 当前选中（弹出动作条）的手牌序号。
  final int? selectedSequence;

  /// 就地选择中可选中的手牌序号集合。
  final Set<int> selectableSequences;

  /// 就地选择中已勾选的手牌序号集合。
  final Set<int> checkedSequences;

  final void Function(int sequence, int code) onCardTap;

  @override
  State<HandBar> createState() => _HandBarState();
}

class _HandBarState extends State<HandBar> with SingleTickerProviderStateMixin {
  /// 扇形重排时长（设计稿第 09 行）。
  static const Duration _rearrangeDuration = Duration(milliseconds: 320);

  /// 排布可用宽度：按 620 设计宽度固定，卡数变化时整排不横向弹动。
  static const double _maxWidth = 620;

  /// 选中/勾选卡的额外上浮。
  static const double _activeLift = 18;

  late final AnimationController _controller;

  /// 0..1 的缓动进度（easeInOutCubic）。
  late final Animation<double> _progress;

  /// 当前在场的手牌槽位（稳定身份，下标即手牌序号）。
  final List<_HandSlot> _slots = [];

  /// 已离场、正在淡出的槽位（重排结束后移除）。
  final List<_HandSlot> _exiting = [];

  final Map<int, _Pose> _fromPoses = {};
  final Map<int, _Pose> _toPoses = {};
  final Map<int, _Pose> _exitPoses = {};

  /// 本回合新入场（淡入）的槽位 id。
  final Set<int> _enteringIds = {};

  int _nextId = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _rearrangeDuration,
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );
    _controller.addStatusListener(_handleAnimationStatus);
    for (final code in widget.cards) {
      _slots.add(_HandSlot(id: _nextId++, code: code));
    }
    _applyLayout(animate: false);
  }

  @override
  void didUpdateWidget(covariant HandBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final cardsChanged = !_sameCodes(oldWidget.cards, widget.cards);
    if (cardsChanged) _syncSlots(widget.cards);
    final selectionChanged =
        oldWidget.selectedSequence != widget.selectedSequence ||
        !_sameSet(oldWidget.checkedSequences, widget.checkedSequences);
    // 旋转屏幕 / 窗口尺寸变化会把 s 变掉，几何必须重算（不能沿用旧 pose）。
    final scaleChanged = oldWidget.scale != widget.scale;
    if (cardsChanged || selectionChanged || scaleChanged) _applyLayout();
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => _buildFan(),
    );
  }

  Widget _buildFan() {
    if (widget.cards.isEmpty) return const SizedBox.shrink();
    final s = widget.scale;
    final t = _progress.value;
    return SizedBox(
      width: _maxWidth * s,
      // 盒高 = 中心卡顶 → 最外侧卡底角（设计稿 159）；选中上浮靠 Clip.none。
      height: HandFanSpec.boxH * s,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 离场卡垫底，避免淡出时盖住滑进来的卡。
          for (final slot in _exiting)
            if (_exitPoses[slot.id] case final pose?)
              _positioned(
                slot: slot,
                pose: pose,
                opacity: (1.0 - t).clamp(0.0, 1.0),
                selected: false,
                selectable: false,
                checked: false,
                onTap: null,
              ),
          for (final i in _fanOrder(_slots.length))
            if (_toPoses[_slots[i].id] case final to?)
              _positioned(
                slot: _slots[i],
                pose: _Pose.lerp(_fromPoses[_slots[i].id] ?? to, to, t),
                opacity: _enteringIds.contains(_slots[i].id) ? t : 1.0,
                selected: widget.selectedSequence == i,
                selectable: widget.selectableSequences.contains(i),
                checked: widget.checkedSequences.contains(i),
                onTap: () => widget.onCardTap(i, _slots[i].code),
              ),
        ],
      ),
    );
  }

  Widget _positioned({
    required _HandSlot slot,
    required _Pose pose,
    required double opacity,
    required bool selected,
    required bool selectable,
    required bool checked,
    required VoidCallback? onTap,
  }) {
    return Positioned(
      key: ValueKey<int>(slot.id),
      left: pose.left,
      bottom: pose.bottom,
      child: Opacity(
        opacity: opacity,
        child: Transform.rotate(
          angle: pose.angle,
          // 设计稿是**绕卡心**旋转（relativeTransform 直接决定了卡心位置）。
          // 绕卡底会额外把卡心往两侧推 (h/2)·sinθ（18° 时约 18 设计 px），
          // 整排会明显比设计稿散。
          alignment: Alignment.center,
          child: _HandCard(
            code: slot.code,
            width: pose.w,
            height: pose.h,
            selected: selected,
            selectable: selectable,
            checked: checked,
            onTap: onTap,
          ),
        ),
      ),
    );
  }

  /// 绘制顺序：由内往外（|k| 升序）。
  ///
  /// 手牌扇面的外圈卡心更低、离镜头更近，设计稿里压在相邻卡之上；
  /// 顶部对方卡背正好相反，所以两处顺序不一致。
  static List<int> _fanOrder(int n) {
    final half = (n - 1) / 2;
    return List<int>.generate(n, (i) => i)
      ..sort((a, b) => (a - half).abs().compareTo((b - half).abs()));
  }

  /// 按「稳定身份」重排槽位：同一卡号优先复用旧槽位（贪心顺序匹配），
  /// 多出来的旧槽位标记离场，新出现的卡号新建槽位并淡入。
  void _syncSlots(List<int> codes) {
    final previous = List<_HandSlot>.of(_slots);
    final used = List<bool>.filled(previous.length, false);
    final next = <_HandSlot>[];
    for (final code in codes) {
      var matched = -1;
      for (var j = 0; j < previous.length; j++) {
        if (!used[j] && previous[j].code == code) {
          matched = j;
          break;
        }
      }
      if (matched >= 0) {
        used[matched] = true;
        next.add(previous[matched]);
      } else {
        final slot = _HandSlot(id: _nextId++, code: code);
        _enteringIds.add(slot.id);
        next.add(slot);
      }
    }
    for (var j = 0; j < previous.length; j++) {
      if (used[j]) continue;
      final slot = previous[j];
      final pose = _currentPose(slot.id);
      if (pose != null) _exitPoses[slot.id] = pose;
      _exiting.add(slot);
      _fromPoses.remove(slot.id);
      _toPoses.remove(slot.id);
    }
    _slots
      ..clear()
      ..addAll(next);
  }

  /// 计算新排布：把当前（可能是动画中间态）位置记为起点，新几何为目标，
  /// 然后从头播放 320ms 缓动。
  void _applyLayout({bool animate = true}) {
    final from = <int, _Pose>{};
    final to = <int, _Pose>{};
    for (var i = 0; i < _slots.length; i++) {
      final slot = _slots[i];
      final target = _poseAt(i, _slots.length);
      to[slot.id] = target;
      from[slot.id] = animate ? (_currentPose(slot.id) ?? target) : target;
    }
    _fromPoses
      ..clear()
      ..addAll(from);
    _toPoses
      ..clear()
      ..addAll(to);
    if (!animate) {
      _controller.value = 1;
      return;
    }
    _controller.forward(from: 0);
  }

  /// 把 [HandFanSpec] 的设计单位几何换成逻辑像素。
  ///
  /// 设计稿是**等尺寸卡绕卡心旋转**排出来的扇形：卡心等距 54.6、夹角
  /// 步进 7.2°、卡心随 |k|² 下沉 30（弧面）。卡宽高因此是常量，但尺寸
  /// 仍然进 [_Pose] 参与插值——将来若给选中卡放大，动画不会「跳大小」。
  _Pose _poseAt(int index, int count) {
    final s = widget.scale;
    final half = (count - 1) / 2;
    final k = half == 0 ? 0.0 : (index - half) / half;
    final lifted =
        widget.selectedSequence == index ||
        widget.checkedSequences.contains(index);
    const w = HandFanSpec.cardW;
    const h = HandFanSpec.cardH;
    final cx = _maxWidth / 2 + (index - half) * HandFanSpec.centerGap;
    // 卡底距盒底：中心卡留 (boxH−cardH)，外圈再下沉 edgeDrop·k²。
    final bottom =
        HandFanSpec.boxH -
        HandFanSpec.cardH -
        HandFanSpec.edgeDrop * k * k +
        (lifted ? _activeLift : 0);
    return _Pose(
      left: (cx - w / 2) * s,
      bottom: bottom * s,
      angle: HandFanSpec.stepAngle * k * math.pi / 180,
      w: w * s,
      h: h * s,
    );
  }

  _Pose? _currentPose(int id) {
    final to = _toPoses[id];
    if (to == null) return _exitPoses[id];
    final from = _fromPoses[id];
    if (from == null) return to;
    return _Pose.lerp(from, to, _progress.value);
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (_exiting.isEmpty && _enteringIds.isEmpty) return;
    setState(() {
      for (final slot in _exiting) {
        _exitPoses.remove(slot.id);
      }
      _exiting.clear();
      _enteringIds.clear();
    });
  }

  static bool _sameCodes(List<int> a, List<int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameSet(Set<int> a, Set<int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final value in a) {
      if (!b.contains(value)) return false;
    }
    return true;
  }
}

/// 手牌槽位：稳定身份 [id]（重排动画的 key）与卡号 [code]。
class _HandSlot {
  const _HandSlot({required this.id, required this.code});

  final int id;
  final int code;
}

/// 单张卡的排布目标（左边距 / 底边距 / 旋转角 / 卡面尺寸）。
///
/// 卡面尺寸也要插值：设计稿的扇形是透视放大，相邻卡宽高不同，
/// 重排时必须一起过渡，否则动画中途会看到卡「跳大小」。
class _Pose {
  const _Pose({
    required this.left,
    required this.bottom,
    required this.angle,
    required this.w,
    required this.h,
  });

  final double left;
  final double bottom;
  final double angle;
  final double w;
  final double h;

  static _Pose lerp(_Pose a, _Pose b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    return _Pose(
      left: a.left + (b.left - a.left) * t,
      bottom: a.bottom + (b.bottom - a.bottom) * t,
      angle: a.angle + (b.angle - a.angle) * t,
      w: a.w + (b.w - a.w) * t,
      h: a.h + (b.h - a.h) * t,
    );
  }
}

class _HandCard extends StatelessWidget {
  const _HandCard({
    required this.code,
    required this.width,
    required this.height,
    required this.selected,
    required this.selectable,
    required this.checked,
    required this.onTap,
  });

  final int code;
  final double width;
  final double height;
  final bool selected;
  final bool selectable;
  final bool checked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final glowColor = checked
        ? HudTheme.heal
        : selectable
        ? HudTheme.cyan
        : selected
        ? HudTheme.gold
        : null;
    // 圆角/描边都按卡宽等比换算（设计稿：64 宽配 5 圆角、1/2 描边），
    // 这样缩放手牌时卡面比例不变。
    final ratio = width / HandFanSpec.cardW;
    final radius = BorderRadius.circular(5 * ratio);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: glowColor ?? HudTheme.panelBorder,
            // 高亮态按设计稿 2px，但收窄到 0.42 倍后不足 1 逻辑 px 会整条
            // 描边糊掉，所以留 0.8 的下限。
            width: glowColor != null
                ? (2 * ratio).clamp(0.8, 2.0)
                : (1 * ratio).clamp(0.4, 1.0),
          ),
          boxShadow: glowColor != null
              ? [
                  BoxShadow(
                    color: glowColor.withValues(alpha: 0.6),
                    blurRadius: 10 * ratio,
                  ),
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: CardImage(
            code: code,
            width: width,
            height: height,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}
