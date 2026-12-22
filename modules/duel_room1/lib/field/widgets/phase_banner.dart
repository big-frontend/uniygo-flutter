import 'package:flutter/material.dart';
import '../../theme/duel_theme.dart';

import 'package:duelink/duelink.dart' show DuelPhase;

const double _hudDesignHeight = 900.0;

/// 阶段切换提示，300 ms 滑入、1000 ms 停留、300 ms 滑出。
class PhaseBanner extends StatefulWidget {
  const PhaseBanner({super.key, required this.phase, this.autoplay = true});

  /// 当前阶段（变化时自动重播）。
  final DuelPhase phase;

  /// 是否自动播放。测试里关掉，避免 pumpAndSettle 等不到静止。
  final bool autoplay;

  /// 设计画布高度，与 `hud_scale.dart` 同一基准（`s = 屏高 / 900`）。
  static const double designHeight = _hudDesignHeight;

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

class _BannerBody extends StatelessWidget {
  const _BannerBody({required this.phase, required this.s});
  final DuelPhase phase;
  final double s;

  @override
  Widget build(BuildContext context) {
    final title = switch (phase) {
      DuelPhase.sp => '准备阶段',
      DuelPhase.m1 => '主要阶段 1',
      DuelPhase.bp => '战斗阶段',
      DuelPhase.m2 => '主要阶段 2',
      DuelPhase.ep => '结束阶段',
      _ => '抽卡阶段',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Colors.transparent,
            DuelTheme.panelGlass,
            DuelTheme.panelGlass,
            Colors.transparent,
          ],
          stops: [0, .22, .78, 1],
        ),
        border: Border.symmetric(
          horizontal: BorderSide(color: DuelTheme.brass, width: s),
        ),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _phaseCode(phase),
                style: DuelTheme.display.copyWith(
                  fontStyle: FontStyle.italic,
                  fontSize: 34 * s,
                  color: DuelTheme.gold,
                ),
              ),
              Container(
                width: 1,
                height: 46 * s,
                margin: EdgeInsets.symmetric(horizontal: 24 * s),
                color: DuelTheme.brass,
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: DuelTheme.display.copyWith(fontSize: 26 * s),
                  ),
                  SizedBox(height: 5 * s),
                  Text(
                    _phaseEnglishLabel(phase),
                    style: DuelTheme.caption.copyWith(fontSize: 12 * s),
                  ),
                ],
              ),
            ],
          ),
        ),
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
