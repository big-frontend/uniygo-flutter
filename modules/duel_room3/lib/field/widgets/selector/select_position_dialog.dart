import 'package:flutter/material.dart';

import '../../../theme/hud_theme.dart';
import 'package:biz/duel/states/select/select_prompt.dart';

class DuelPositionDialog extends StatelessWidget {
  const DuelPositionDialog({
    super.key,
    required this.select,
    required this.onPick,
  });

  final SelectPrompt select;

  /// 选中某个表示形式（0x1 表侧攻击 / 0x4 表侧守备 / 0x8 里侧守备）。
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    // 表示形式候选：基类 options 已覆盖全部变体（无候选项的变体为空表），
    // 调用方不再对变体做 switch（见 SelectPrompt.options 的约定）。
    final options = select.options;
    final entries = <(String, IconData, int)>[
      for (final option in options)
        if (option.position != null)
          (
            _positionLabel(option.position!),
            _positionIcon(option.position!),
            option.position!,
          ),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: HudTheme.glowPanel(radius: 16),
      child: SingleChildScrollView(
        primary: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('选择表示形式', style: HudTheme.title),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              runSpacing: 8,
              children: [
                for (final (label, icon, pos) in entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: InkWell(
                      onTap: () => onPick(pos),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: HudTheme.panel(radius: 12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(icon, color: HudTheme.cyan, size: 26),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                style: HudTheme.caption.copyWith(
                                  color: HudTheme.textPrimary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _positionLabel(int position) => switch (position) {
    0x1 => '表侧攻击',
    0x4 => '表侧守备',
    0x8 => '里侧守备',
    _ => '表示 $position',
  };

  static IconData _positionIcon(int position) => switch (position) {
    0x1 => Icons.north,
    0x4 => Icons.swap_horiz,
    0x8 => Icons.flip_to_back,
    _ => Icons.help_outline,
  };
}
