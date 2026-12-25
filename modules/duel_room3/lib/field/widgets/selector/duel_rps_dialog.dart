import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';

import '../../../theme/hud_theme.dart';

/// 局内猜拳（MSG_ROCK_PAPER_SCISSORS）弹窗。
///
/// 与开局猜拳页同一套图标/文案；这是必答窗口，没有取消按钮。
class DuelRpsDialog extends StatelessWidget {
  const DuelRpsDialog({super.key, required this.onPick});

  final ValueChanged<HandType> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 360,
      padding: const EdgeInsets.all(12),
      decoration: HudTheme.glowPanel(radius: 16),
      child: SingleChildScrollView(
        primary: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('猜拳', style: HudTheme.title),
            const SizedBox(height: 6),
            Text('请选择剪刀、石头或布', style: HudTheme.caption.copyWith(fontSize: 11)),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                _RpsButton(
                  icon: Icons.content_cut,
                  label: '剪刀',
                  onTap: () => onPick(HandType.scissors),
                ),
                _RpsButton(
                  icon: Icons.circle_outlined,
                  label: '石头',
                  onTap: () => onPick(HandType.rock),
                ),
                _RpsButton(
                  icon: Icons.back_hand_outlined,
                  label: '布',
                  onTap: () => onPick(HandType.paper),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RpsButton extends StatelessWidget {
  const _RpsButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 78,
        height: 84,
        decoration: HudTheme.panel(radius: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: HudTheme.cyan, size: 30),
            const SizedBox(height: 6),
            Text(
              label,
              style: HudTheme.caption.copyWith(color: HudTheme.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}
