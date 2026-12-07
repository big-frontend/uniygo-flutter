import 'package:biz/duel/field/select_window_state.dart';
import 'package:biz/duel/models/select_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/hud_theme.dart';

class DuelPositionDialog extends ConsumerWidget {
  const DuelPositionDialog({required this.select});

  final SelectState select;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(selectWindowProvider.notifier);
    final generation = select.generation;
    final entries = <(String, IconData, int)>[
      for (final option in select.options)
        if (option.position != null)
          (
            _positionLabel(option.position!),
            _positionIcon(option.position!),
            option.position!,
          ),
    ];
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: HudTheme.glowPanel(radius: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('选择表示形式', style: HudTheme.title),
          const SizedBox(height: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (label, icon, pos) in entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: InkWell(
                    onTap: () => notifier.respondSelectPosition(
                      pos,
                      generation: generation,
                    ),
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
                          Text(
                            label,
                            style: HudTheme.caption.copyWith(
                              color: HudTheme.textPrimary,
                            ),
                            textAlign: TextAlign.center,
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
