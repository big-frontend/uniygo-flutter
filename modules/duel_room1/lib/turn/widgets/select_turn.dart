import 'package:flutter/material.dart';
import '../../theme/duel_theme.dart';
import '../../widgets/stage_selection_panel_host.dart';

class TpSelect extends StatelessWidget {
  final void Function(bool) onSendTp;
  final bool enabled;
  final bool? selected;

  const TpSelect({
    super.key,
    required this.onSendTp,
    this.enabled = true,
    this.selected,
  });

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 548),
    child: Row(
      children: [
        for (final first in [true, false]) ...[
          if (!first) const SizedBox(width: 18),
          Expanded(
            child: DuelChoice(
              key: ValueKey(first ? 'tp-select-first' : 'tp-select-second'),
              label: first ? '先攻' : '后攻',
              tone: first ? DuelTheme.aqua : DuelTheme.rose,
              icon: first ? Icons.bolt_rounded : Icons.shield_outlined,
              hint: first ? '率先展开场面' : '观察对手再行动',
              selected: selected == first,
              onTap: enabled ? () => onSendTp(first) : null,
            ),
          ),
        ],
      ],
    ),
  );
}
