import 'package:biz/duel/field/select_window_state.dart';
import 'package:biz/duel/models/select_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/hud_theme.dart';
import '../../models/select_modal.dart';
import 'select_window_dispatch.dart';

/// 就地选择操作栏（对照 room2 select_prompt_layer 的 inline bar）。
class DuelInlineActionBar extends ConsumerWidget {
  const DuelInlineActionBar({required this.select});

  final SelectWindowState select;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = select.currentSelect!;
    final selectN = ref.read(selectWindowProvider.notifier);
    final cancelLabel = inlineCancelLabel(current);
    final action = inlineSelectAction(current);
    if (cancelLabel == null && action == InlineSelectAction.none) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: HudTheme.glowPanel(radius: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cancelLabel != null) ...[
            TextButton(
              onPressed: selectN.cancelInlineSelect,
              style: TextButton.styleFrom(
                foregroundColor: HudTheme.danger,
                minimumSize: const Size(0, 34),
              ),
              child: Text(cancelLabel),
            ),
            const SizedBox(width: 6),
          ],
          if (action == InlineSelectAction.confirm)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: HudTheme.cyanDim,
                disabledBackgroundColor: Colors.grey.shade800,
              ),
              icon: const Icon(Icons.check, size: 18),
              label: Text('确认 (${select.inlineSelectedCount})'),
              // confirmInlineSelect 内部按类型分发（tribute/sum/card）并
              // 先做 SUM 引擎校验，非法组合不发包（避免 MSG_RETRY）。
              onPressed: select.inlineSelectCanConfirm
                  ? selectN.confirmInlineSelect
                  : null,
            ),
          if (action == InlineSelectAction.finish)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: HudTheme.cyanDim,
                disabledBackgroundColor: Colors.grey.shade800,
              ),
              icon: const Icon(Icons.done_all, size: 18),
              label: const Text('完成'),
              // unselect 的「完成」必须回 -1（finishInlineUnselect），
              // 不能走 respondInlineMulti（它只特判 tribute/sum）。
              onPressed: select.inlineSelectCanConfirm
                  ? selectN.finishInlineUnselect
                  : null,
            ),
        ],
      ),
    );
  }
}
