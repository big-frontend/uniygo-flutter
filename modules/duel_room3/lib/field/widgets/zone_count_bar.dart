import 'package:flutter/material.dart';

import '../../theme/hud_theme.dart';

/// 双方 HAND / DECK / EXTRA / GY / B 区域计数条（紧凑 chip 风格）。
///
/// 数据由调用方从 duelFieldProvider 派生传入（selfDeck / selfExtra /
/// selfGrave / selfRemoved / selfHand.length 等），本组件不做任何状态读取，
/// 保持纯展示 + 回调，便于 widget 测试与复用。
///
/// GY / EXTRA / B 可点击打开 room3 已有的区域浏览器
/// （FieldOverlayNotifier.openZoneBrowser），HAND / DECK 只读。
class ZoneCountBar extends StatelessWidget {
  const ZoneCountBar({
    super.key,
    required this.handCount,
    required this.deckCount,
    required this.extraCount,
    required this.graveCount,
    required this.removedCount,
    this.onExtraTap,
    this.onGraveTap,
    this.onRemovedTap,
    this.scale = 1.0,
  });

  final int handCount;
  final int deckCount;
  final int extraCount;
  final int graveCount;
  final int removedCount;
  final VoidCallback? onExtraTap;
  final VoidCallback? onGraveTap;
  final VoidCallback? onRemovedTap;

  /// 设计 px → 逻辑 px 的缩放系数（`s = 屏高 / 900`，与 [DuelHudLayer] 同源）。
  ///
  /// 本组件内部所有尺寸都按设计稿 1600×900 的画布给：外框内距 8/4、chip
  /// 内距 7/3、字号 10。**必须乘 s**，否则实机上这条会被画成设计稿的
  /// 2.4 倍大小——它和名牌（32 设计 px 高）并排，比例一错立刻能看出来。
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8 * s, vertical: 4 * s),
      decoration: HudTheme.panel(radius: 12 * s),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ZoneChip(label: 'HAND', count: handCount, scale: s),
          SizedBox(width: 4 * s),
          _ZoneChip(label: 'DECK', count: deckCount, scale: s),
          SizedBox(width: 4 * s),
          _ZoneChip(
            label: 'EXTRA',
            count: extraCount,
            onTap: onExtraTap,
            scale: s,
          ),
          SizedBox(width: 4 * s),
          _ZoneChip(
            label: 'GY',
            count: graveCount,
            onTap: onGraveTap,
            scale: s,
          ),
          SizedBox(width: 4 * s),
          _ZoneChip(
            label: 'B',
            count: removedCount,
            onTap: onRemovedTap,
            scale: s,
          ),
        ],
      ),
    );
  }
}

class _ZoneChip extends StatelessWidget {
  const _ZoneChip({
    required this.label,
    required this.count,
    required this.scale,
    this.onTap,
  });

  final String label;
  final int count;
  final double scale;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final tappable = onTap != null;
    final accent = tappable ? HudTheme.cyan : HudTheme.textSecondary;
    final radius = BorderRadius.circular(9 * s);
    final chip = Container(
      padding: EdgeInsets.symmetric(horizontal: 7 * s, vertical: 3 * s),
      decoration: BoxDecoration(
        color: tappable
            ? HudTheme.cyan.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: radius,
        border: Border.all(
          color: tappable
              ? HudTheme.cyan.withValues(alpha: 0.5)
              : HudTheme.panelBorder,
          // 0.42 倍时 1 设计 px 只剩 0.42 逻辑 px（≈1.2 物理 px），
          // 再细就整条描边消失了，所以给个下限。
          width: (1 * s).clamp(0.4, 1.0),
        ),
      ),
      child: Text.rich(
        TextSpan(
          style: TextStyle(
            color: accent,
            fontSize: 10 * s,
            fontWeight: FontWeight.w600,
          ),
          children: [
            TextSpan(text: '$label '),
            TextSpan(
              text: '$count',
              style: const TextStyle(
                color: HudTheme.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
    if (!tappable) return chip;
    return InkWell(onTap: onTap, borderRadius: radius, child: chip);
  }
}
