import 'package:flutter/material.dart';

import 'package:biz/duel/states/action_menu_state.dart';

import 'action_menu.dart';

/// 阶段操作与手牌、场地卡片共用同一套紧凑菜单尺寸。
class PhaseActionMenu extends StatelessWidget {
  final List<ActionMenuEntry> actions;
  final VoidCallback? onClose;

  const PhaseActionMenu({super.key, required this.actions, this.onClose});

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return TapRegion(
      key: const ValueKey('phase-action-menu'),
      enabled: onClose != null,
      consumeOutsideTaps: true,
      onTapOutside: (_) => onClose?.call(),
      child: ActionMenu(actions: actions),
    );
  }
}
