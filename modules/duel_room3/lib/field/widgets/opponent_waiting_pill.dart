import 'package:flutter/material.dart';

import '../../theme/cyber_palette.dart';

/// 对手等待条（MSG_WAITING）——设计稿 Ardot 688:1。
///
/// 132×40 @1600×900：深蓝底 + 细品红描边 + 左侧品红竖条 + 品红圆点 +
/// 单行 12px「等待对方选择」。它取代原先带 spinner 的「对方 行动中…」
/// 胶囊条，属于常驻浮层，尺寸按 [scale]（屏高 / 900）缩放。
class OpponentWaitingPill extends StatelessWidget {
  const OpponentWaitingPill({
    super.key,
    this.scale = 1.0,
    this.text = '等待对方选择',
  });

  /// 设计 px → 逻辑 px（与场地页 HUD 同一条 s）。
  final double scale;

  final String text;

  static const Color _accent = Color(0xFFFF2E88);
  static const Color _background = Color(0xF5071624);
  static const Color _border = Color(0x59FF2E88);

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final radius = BorderRadius.circular(2 * s);
    return Container(
      width: 132 * s,
      height: 40 * s,
      decoration: BoxDecoration(
        color: _background,
        borderRadius: radius,
        border: Border.all(color: _border, width: (1 * s).clamp(0.5, 1.0)),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            // 左侧品红竖条（F05 opp wait bar）。
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4 * s, color: _accent),
            ),
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 品红状态点（F05 opp wait dot）。
                  Container(
                    width: 8 * s,
                    height: 8 * s,
                    decoration: BoxDecoration(
                      color: _accent,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: _accent.withValues(alpha: 0.55),
                          blurRadius: 6 * s,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8 * s),
                  Text(
                    text,
                    maxLines: 1,
                    style: TextStyle(
                      color: CyberPalette.fieldText,
                      fontSize: 12 * s,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.2 * s,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
