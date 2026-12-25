import 'package:flutter/material.dart';

import '../../widgets/astral_frame.dart';
import '../../theme/duel_style.dart';
import '../../theme/hud_theme.dart';

/// 先攻 / 后攻选择按钮。
class TurnButton extends StatelessWidget {
  const TurnButton({
    super.key,
    required this.width,
    required this.height,
    required this.label,
    required this.caption,
    required this.enabled,
    required this.onTap,
  });

  final double width;
  final double height;
  final String label;
  final String caption;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = label == '先攻' ? duelGold : duelCyan;
    return SizedBox(
      width: width,
      height: height,
      child: Opacity(
        opacity: enabled ? 1 : .55,
        child: AstralFrame(
          color: color,
          highlight: enabled,
          cut: 12,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: enabled ? onTap : null,
              hoverColor: color.withValues(alpha: .16),
              splashColor: color.withValues(alpha: .3),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (height >= 80)
                    Icon(
                      label == '先攻' ? Icons.bolt : Icons.shield_outlined,
                      size: 24,
                      color: color,
                    ),
                  Text(
                    label,
                    style: HudTheme.body.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: enabled ? color : duelSub,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(caption, style: HudTheme.caption.copyWith(fontSize: 11)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
