import 'package:flutter/material.dart';

import 'package:duel_room3/field/util/hud.dart';
import 'package:duelink/duelink.dart' show DuelPhase;

/// 设计稿 F03 的「回合阶段提示」横幅（L4a 浮层）。
///
/// ## 动效规格（设计稿 `03 动效时间轴 / 状态事件` 第 01 行）
///
/// | 项 | 值 |
/// |---|---|
/// | 触发消息 | `MSG_NEW_PHASE (41)` |
/// | 状态事件 | `setPhaseFromStream(phase, phaseLabel)` |
/// | 时间轴 | **in 300 / hold 1000 / out 300 ms** |
/// | 缓动 | `easeInOutCubic` |
/// | 目标 | `playNewPhase` |
///
/// 方向是**从右往左**（设计稿横幅上方那排 `◀- - - -` 箭头）：入场自
/// 屏幕右侧滑入，出场继续向左滑出，总时长 1600ms。位移距离按「完全
/// 移出 1600 画幅」取——横幅静止时占 x 499..1101，左右各 1101px，
/// 即 1101/602 = 1.83 个横幅宽度，在 300ms 内恰好是一个常规转场速度。
///
/// 纯位移会让 300ms 的甩动显得生硬，所以入场前 120ms、出场后 120ms
/// 各配一段淡入淡出（`easeOut` / `easeIn`），位移本身保持设计稿的
/// `easeInOutCubic`。
///
/// ## 视觉规格（F03 实测，设计画布 1600×900）
///
/// - 横幅 `602×90`，居中，顶边 y=385；圆角 8，描边 2px `#A4C739`
/// - 底色 `#0A2030`（与外框之间**没有**外发光，设计稿是干净锐边）
/// - 左侧亮条 5px `#D7FF3E`（比描边亮一档，1px 描边压在其左侧）
/// - 当前阶段方块 `78×66`，内缩 (8, 12)，圆角 5，填充 `#122A14`
/// - 大标题 `BATTLE PHASE` 15px / w700 / `#E9FBFF`
/// - 阶段序列 `DP · SP · M1 · BP · M2 · EP` 10px / `#9FB4BE`
///
/// 设计稿是**交付规格页**，除了上面这些图形，其余绿字都是标注，一律
/// 不实现（它们恰好都排在横幅右半边的留白里，所以横幅右边是真空白）：
///
/// | 标注 | 含义 |
/// |---|---|
/// | `L4a` | 浮层层级 |
/// | `PHASE` / `300·1000·300` | 这条动效的 in·hold·out 时长码 |
/// | `右→左 slide in 300ms / hold 1000ms / slide out 300ms` | 方向与时长 |
/// | 底部 `MSG_NEW_PHASE (41)` / `easeInOutCubic` 时间轴 | 事件与缓动 |
class PhaseBanner extends StatefulWidget {
  const PhaseBanner({super.key, required this.phase, this.autoplay = true});

  /// 当前阶段（变化时自动重播）。
  final DuelPhase phase;

  /// 是否自动播放。测试里关掉，避免 pumpAndSettle 等不到静止。
  final bool autoplay;

  /// 设计画布高度，与 `hud_scale.dart` 同一基准（`s = 屏高 / 900`）。
  static const double designHeight = kHudDesignHeight;

  // ── 几何（设计 px）──
  static const double bannerWidth = 602;
  static const double bannerHeight = 90;
  static const double bannerTop = 385;

  // ── 时间轴（设计稿 `in 300 / hold 1000 / out 300`）──
  static const int inMs = 300;
  static const int holdMs = 1000;
  static const int outMs = 300;
  static const Duration duration = Duration(
    milliseconds: inMs + holdMs + outMs,
  );

  /// 滑动距离（横幅宽度的倍数）。
  ///
  /// `1101 / 602`：静止位左边距 499、屏宽 1600，向右滑出需要
  /// 1600-499=1101，向左滑出需要 499+602=1101，两侧恰好相等。
  static const double travel = 1101 / 602;

  @override
  State<PhaseBanner> createState() => _PhaseBannerState();
}

class _PhaseBannerState extends State<PhaseBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _slide;
  late final Animation<double> _fade;

  /// 淡入淡出各占的时长：位移的前后 40% 会被淡化，观感上就不再是
  /// 「一块板子从边上甩进来」。
  static const int _fadeMs = 120;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: PhaseBanner.duration,
    );
    _slide = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: PhaseBanner.travel,
          end: 0,
        ).chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: PhaseBanner.inMs.toDouble(),
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(0),
        weight: PhaseBanner.holdMs.toDouble(),
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0,
          end: -PhaseBanner.travel,
        ).chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: PhaseBanner.outMs.toDouble(),
      ),
    ]).animate(_controller);
    _fade = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0,
          end: 1,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: _fadeMs.toDouble(),
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1),
        weight: (PhaseBanner.duration.inMilliseconds - 2 * _fadeMs).toDouble(),
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1,
          end: 0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: _fadeMs.toDouble(),
      ),
    ]).animate(_controller);

    if (widget.autoplay) {
      // 首帧后再起播：initState 里 forward 会在第一帧就跳到中间值。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.forward(from: 0);
      });
    }
  }

  @override
  void didUpdateWidget(covariant PhaseBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 真实游戏里由 MSG_NEW_PHASE 推新阶段；预览页换 phase 即重播。
    if (widget.autoplay && oldWidget.phase != widget.phase) {
      _controller.forward(from: 0);
    }
  }

  /// 手动重播（等价于 `playNewPhase`）。
  void play() => _controller.forward(from: 0);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final s = constraints.maxHeight / PhaseBanner.designHeight;
            final w = PhaseBanner.bannerWidth * s;
            final h = PhaseBanner.bannerHeight * s;
            if (s <= 0) return const SizedBox.shrink();
            return AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                // 只在播放期间挂载。播完（completed）就整块摘掉，而不是
                // 留一块停在屏外的板子继续参与合成。
                if (_controller.isDismissed || _controller.isCompleted) {
                  return const SizedBox.shrink();
                }
                return Stack(
                  children: [
                    Positioned(
                      left: (constraints.maxWidth - w) / 2 + _slide.value * w,
                      top: PhaseBanner.bannerTop * s,
                      width: w,
                      height: h,
                      child: Opacity(
                        opacity: _fade.value.clamp(0.0, 1.0),
                        child: child,
                      ),
                    ),
                  ],
                );
              },
              child: _BannerBody(phase: widget.phase, s: s),
            );
          },
        ),
      ),
    );
  }
}

// ───────────────────────── 横幅本体 ─────────────────────────

/// 横幅的静态版式：简化版。
///
/// 只保留阶段代号 + 阶段英文名两行信息，去掉设计稿 F03 的左侧能量条、
/// 阶段方块与阶段序列轴；尺寸从固定 602x90 收敛为内容自适应。
/// 动画与生命周期（滑入 / 停留 / 滑出）保持原实现不变。
class _BannerBody extends StatelessWidget {
  const _BannerBody({required this.phase, required this.s});

  final DuelPhase phase;
  final double s;

  /// 描边（设计稿实测 (164,199,57)）。
  static const Color _border = Color(0xFFA4C739);

  /// 阶段代号（沿用设计稿的亮绿强调色）。
  static const Color _accent = Color(0xFFD7FF3E);

  /// 横幅底色（(10,32,48)）。
  static const Color _fill = Color(0xFF0A2030);

  /// 标题（(233,251,255)）。
  static const Color _title = Color(0xFFE9FBFF);

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: 24 * s, vertical: 14 * s),
      decoration: BoxDecoration(
        color: _fill,
        borderRadius: BorderRadius.circular(8 * s),
        border: Border.all(color: _border, width: 2 * s),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _phaseCode(phase),
            style: TextStyle(
              fontSize: 21 * s,
              height: 1,
              color: _accent,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w800,
              letterSpacing: 1 * s,
            ),
          ),
          SizedBox(height: 8 * s),
          Text(
            _phaseEnglishLabel(phase),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15 * s,
              height: 1,
              color: _title,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8 * s,
            ),
          ),
        ],
      ),
    );
  }
}

/// 阶段代号（横幅左侧的 DP/SP/M1…）。
String _phaseCode(DuelPhase phase) => switch (phase) {
  DuelPhase.sp => 'SP',
  DuelPhase.m1 => 'M1',
  DuelPhase.bp => 'BP',
  DuelPhase.m2 => 'M2',
  DuelPhase.ep => 'EP',
  _ => 'DP',
};

/// 阶段英文全称（横幅大标题，设计稿写作 L4a BATTLE PHASE）。
String _phaseEnglishLabel(DuelPhase phase) => switch (phase) {
  DuelPhase.sp => 'STANDBY PHASE',
  DuelPhase.m1 => 'MAIN PHASE 1',
  DuelPhase.bp => 'BATTLE PHASE',
  DuelPhase.m2 => 'MAIN PHASE 2',
  DuelPhase.ep => 'END PHASE',
  _ => 'DRAW PHASE',
};
