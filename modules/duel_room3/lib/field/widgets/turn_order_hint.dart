import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/cyber_palette.dart';
import '../../theme/hud_theme.dart';

/// 先后攻提示：居中短暂展示一次，自带淡入 → 停留 → 淡出 → onDismiss 生命周期。
///
/// 对照 room1 turn_order_hint.dart 的触发与动画：调用方（场地页）监听房间
/// stage 进入 RoomInDuel 时挂载，onDismiss 回调里把本组件从树中移除。
/// room1 用 3200ms 停留，本房按需求收敛到约 2 秒（2000ms 停留 + 400ms 淡出）。
class TurnOrderHint extends StatefulWidget {
  const TurnOrderHint({
    super.key,
    required this.isFirst,
    this.isDuelist = true,
    this.onDismiss,
    this.scale = 1.0,
  });

  final bool isFirst;

  /// 当前玩家是否为决斗者。观战者没有先后攻立场（`isFirst` 只是
  /// 座位对齐的副产品），文案改用「先攻方 / 后攻方」。
  final bool isDuelist;

  final VoidCallback? onDismiss;

  /// 设计 px → 逻辑 px 的缩放系数（`s = 屏高 / 900`）。
  ///
  /// 本卡只在开局出现 2 秒，尺寸按设计稿 1600×900 给（内距 32/20、图标 36、
  /// 主字 26）。它和 [PhaseBanner] 是同一次转场的两张卡，**必须用同一条 s**，
  /// 否则开局「横幅 → 提示」会一大一小地跳一档。
  final double scale;

  @override
  State<TurnOrderHint> createState() => _TurnOrderHintState();
}

class _TurnOrderHintState extends State<TurnOrderHint> {
  static const _fadeDuration = Duration(milliseconds: 400);
  static const _holdDuration = Duration(milliseconds: 2000);

  double _opacity = 0.0;
  Timer? _holdTimer;
  Timer? _fadeTimer;

  @override
  void initState() {
    super.initState();
    // 首帧后再置 1，让 AnimatedOpacity 真正从 0 过渡到 1（否则首帧即满）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _opacity = 1.0);
    });
    _holdTimer = Timer(_holdDuration, () {
      if (!mounted) return;
      setState(() => _opacity = 0.0);
      _fadeTimer = Timer(_fadeDuration, () {
        if (mounted) widget.onDismiss?.call();
      });
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _fadeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    final accent = widget.isFirst ? HudTheme.cyan : HudTheme.gold;
    final icon = widget.isFirst ? Icons.flash_on : Icons.shield;
    final label = widget.isDuelist
        ? (widget.isFirst ? '你先攻' : '你后攻')
        : (widget.isFirst ? '先攻方' : '后攻方');
    final subtitle = widget.isFirst ? 'First Turn' : 'Second Turn';
    return AnimatedOpacity(
      opacity: _opacity,
      duration: _fadeDuration,
      curve: Curves.easeOutCubic,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 32 * s, vertical: 20 * s),
        decoration: BoxDecoration(
          color: CyberPalette.voidBlack.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(16 * s),
          border: Border.all(
            color: accent.withValues(alpha: 0.85),
            width: (1.5 * s).clamp(0.6, 1.5),
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.28),
              blurRadius: 24 * s,
              spreadRadius: 2 * s,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: accent, size: 36 * s),
            SizedBox(height: 10 * s),
            Text(
              label,
              style: TextStyle(
                color: accent,
                fontSize: 26 * s,
                fontWeight: FontWeight.w800,
                letterSpacing: 2 * s,
              ),
            ),
            SizedBox(height: 6 * s),
            Text(
              subtitle,
              style: HudTheme.caption.copyWith(
                fontSize: 11 * s,
                letterSpacing: 1.5 * s,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
