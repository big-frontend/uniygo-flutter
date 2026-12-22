import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import '../../theme/duel_theme.dart';
import '../../widgets/stage_selection_panel_host.dart';

extension HandFace on HandType {
  String get label => switch (this) {
    HandType.scissors => '剪刀',
    HandType.rock => '石头',
    HandType.paper => '布',
    HandType.unknown => '未知',
  };
  IconData get icon => switch (this) {
    HandType.scissors => Icons.content_cut_rounded,
    HandType.rock => Icons.sports_mma_outlined,
    HandType.paper => Icons.pan_tool_outlined,
    HandType.unknown => Icons.question_mark,
  };
  Color get tone => switch (this) {
    HandType.scissors => DuelTheme.aqua,
    HandType.rock => DuelTheme.gold,
    HandType.paper => DuelTheme.rose,
    HandType.unknown => DuelTheme.textMuted,
  };
}

class HandSelect extends StatelessWidget {
  final void Function(HandType) onSendHand;
  final bool enabled;
  final HandType? selected;

  const HandSelect({
    super.key,
    required this.onSendHand,
    this.enabled = true,
    this.selected,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final hand in [
        HandType.scissors,
        HandType.rock,
        HandType.paper,
      ]) ...[
        if (hand != HandType.scissors) const SizedBox(width: 14),
        Expanded(
          child: DuelChoice(
            key: ValueKey('hand-select-${hand.name}'),
            icon: hand.icon,
            label: hand.label,
            tone: hand.tone,
            selected: selected == hand,
            onTap: enabled ? () => onSendHand(hand) : null,
          ),
        ),
      ],
    ],
  );
}
