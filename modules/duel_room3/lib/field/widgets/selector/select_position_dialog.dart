import 'package:biz/duel/field/select_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/hud_theme.dart';
import 'package:biz/duel/states/select/select_prompt.dart';

class DuelPositionDialog extends ConsumerWidget {
  const DuelPositionDialog({
    required this.select,
    required this.generation,
  });

  final SelectPrompt select;

  /// 作答槽位序号（SelectState.generation），回包时原样带回。
  final int generation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(selectProvider.notifier);
    // 表示形式候选：携带 options 的窗口变体各自持有该字段（空表兜底）。
    final options = switch (select) {
      CardPrompt(:final options) ||
      ChainPrompt(:final options) ||
      OptionPrompt(:final options) ||
      AnnounceNumberPrompt(:final options) ||
      AnnounceAttribPrompt(:final options) ||
      AnnounceRacePrompt(:final options) ||
      PositionPrompt(:final options) ||
      EffectYnPrompt(:final options) ||
      PlacePrompt(:final options) ||
      TributePrompt(:final options) ||
      UnselectPrompt(:final options) ||
      SumPrompt(:final options) ||
      CounterPrompt(:final options) ||
      SortPrompt(:final options) => options,
      _ => const <SelectOption>[],
    };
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
