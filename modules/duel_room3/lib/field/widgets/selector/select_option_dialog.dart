import 'package:biz/duel/field/select_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/cyber_palette.dart';
import '../../../theme/hud_theme.dart';
import 'package:biz/duel/states/select/select_prompt.dart';

/// 选项/宣言数值/宣言属性种族的列表弹窗。
class DuelOptionDialog extends ConsumerWidget {
  const DuelOptionDialog({
    required this.select,
    required this.generation,
    required this.hint,
  });

  final SelectPrompt select;

  /// 作答槽位序号（SelectState.generation），回包时原样带回。
  final int generation;

  /// 引擎下发的选择提示（SelectState.hint）。
  final String? hint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(selectProvider.notifier);
    // 候选项：option / announce* 变体各自持有该字段，其余变体为空表。
    final options = switch (select) {
      OptionPrompt(:final options) ||
      AnnounceNumberPrompt(:final options) ||
      AnnounceAttribPrompt(:final options) ||
      AnnounceRacePrompt(:final options) => options,
      _ => const <SelectOption>[],
    };
    void respond(int index) {
      switch (select) {
        case AnnounceNumberPrompt():
          notifier.respondAnnounceNumber(index, generation: generation);
        case AnnounceAttribPrompt():
          notifier.respondAnnounceAttrib(index, generation: generation);
        case AnnounceRacePrompt():
          notifier.respondAnnounceRace(index, generation: generation);
        default:
          notifier.respondSelectOption(index, generation: generation);
      }
    }

    return Container(
      width: 360,
      padding: const EdgeInsets.all(16),
      decoration: HudTheme.glowPanel(radius: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(hint ?? '请选择一项', style: HudTheme.title),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (var i = 0; i < options.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: CyberPalette.cyanDeep,
                        foregroundColor: HudTheme.textPrimary,
                      ),
                      onPressed: () => respond(i),
                      child: Text(options[i].label ?? '选项 ${i + 1}'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
