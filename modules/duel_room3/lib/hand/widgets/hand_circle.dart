import 'package:flutter/material.dart';

import '../../theme/duel_style.dart';

/// 猜拳手势圆盘。
class HandCircle extends StatelessWidget {
  const HandCircle({
    super.key,
    required this.size,
    this.hand,
    this.highlight = false,
  });

  final double size;
  final int? hand;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final color = highlight ? duelCyan : duelDanger;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            const Color(0xff060c1c),
            const Color(0xff101c33),
            color.withValues(alpha: .42),
            const Color(0xff050e21),
          ],
          stops: const [0, .72, .93, 1],
        ),
        border: Border.all(color: color, width: 1.5),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: .25), blurRadius: 18),
        ],
      ),
      alignment: Alignment.center,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        child: hand == null
            ? Text(
                '?',
                style: TextStyle(
                  color: color,
                  fontSize: size * 0.34,
                  fontWeight: FontWeight.w700,
                ),
              )
            : Icon(
                _handIcon(hand!),
                color: highlight ? duelCyan : duelTextColor,
                size: size * 0.4,
              ),
      ),
    );
  }
}

IconData _handIcon(int hand) => switch (hand) {
  1 => Icons.content_cut,
  2 => Icons.circle_outlined,
  3 => Icons.back_hand_outlined,
  _ => Icons.help_outline,
};
