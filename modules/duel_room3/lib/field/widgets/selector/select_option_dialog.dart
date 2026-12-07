import 'package:biz/duel/field/select_window_state.dart';
import 'package:biz/duel/models/select_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/cyber_palette.dart';
import '../../../theme/hud_theme.dart';

/// 选项/宣言数值/宣言属性种族的列表弹窗。
class DuelOptionDialog extends ConsumerWidget {
  const DuelOptionDialog({required this.select});

  final SelectState select;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(selectWindowProvider.notifier);
    final generation = select.generation;
    void respond(int index) {
      switch (select.type) {
        case SelectType.announceNumber:
          notifier.respondAnnounceNumber(index, generation: generation);
        case SelectType.announceAttrib:
          notifier.respondAnnounceAttrib(index, generation: generation);
        case SelectType.announceRace:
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
          Text(select.hint ?? '请选择一项', style: HudTheme.title),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (var i = 0; i < select.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: CyberPalette.cyanDeep,
                        foregroundColor: HudTheme.textPrimary,
                      ),
                      onPressed: () => respond(i),
                      child: Text(select.options[i].label ?? '选项 ${i + 1}'),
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
