import 'package:flutter/material.dart';

import '../../widgets/astral_frame.dart';
import '../../theme/duel_style.dart';
import '../../theme/hud_theme.dart';

/// 猜拳手势按钮（石头 / 剪刀 / 布）。
class HandButton extends StatelessWidget {
  const HandButton({
    super.key,
    required this.width,
    required this.height,
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final double width;
  final double height;
  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? duelCyan : duelSub;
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
                  Icon(icon, color: color, size: height * 0.4),
                  SizedBox(height: height * 0.1),
                  Text(
                    label,
                    style: HudTheme.caption.copyWith(
                      fontSize: 12,
                      color: enabled ? duelTextColor : duelSub,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
