import 'package:flutter/material.dart';

import '../../theme/hud_theme.dart';

/// 观战者的等待条：没有「我方 / 对方」立场，沿用中性的 ENG 座位称谓。
/// 决斗者用设计稿的 [OpponentWaitingPill]，观战者保留原 spinner 胶囊条。
class ObserverWaitingChip extends StatelessWidget {
  const ObserverWaitingChip({
    super.key,
    required this.label,
    required this.scale,
  });

  final String label;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 14 * scale,
        vertical: 6 * scale,
      ),
      decoration: HudTheme.panel(radius: 16 * scale),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 12 * scale,
            height: 12 * scale,
            child: CircularProgressIndicator(
              strokeWidth: (2 * scale).clamp(0.8, 2.0),
              color: HudTheme.cyan,
            ),
          ),
          SizedBox(width: 8 * scale),
          Text(
            '$label 行动中…',
            style: HudTheme.caption.copyWith(fontSize: 11 * scale),
          ),
        ],
      ),
    );
  }
}
