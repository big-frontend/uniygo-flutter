import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

import 'package:duel_room1/duel_room_layout.dart';
import 'package:biz/duel/states/action_menu_state.dart';
import 'package:duel_room1/theme/duel_theme.dart';

class ActionMenu extends StatelessWidget {
  final List<ActionMenuEntry> actions;

  /// 点击菜单外收起（为 null 时不监听外部点击）。
  final VoidCallback? onDismiss;

  const ActionMenu({super.key, required this.actions, this.onDismiss});

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) {
      return const SizedBox.shrink();
    }

    final spec = DuelRoomLayoutSpec.resolve(
      DuelRoomLayout.of(context).viewport,
      EdgeInsets.zero,
    );
    final s = spec.actionScale;
    final width = menuWidthFor(spec);
    final tapHeight = (44 * s).clamp(32.0, 64.0);
    final menu = ConstrainedBox(
      key: const ValueKey('action-menu'),
      constraints: BoxConstraints(
        maxWidth: width,
        maxHeight: spec.safeRect.height * .7,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10 * s),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            width: width,
            padding: EdgeInsets.all(
              (spec.profile == DuelViewport.phone ? 6 : 10) * s,
            ),
            decoration: BoxDecoration(
              color: DuelTheme.panelGlass,
              borderRadius: BorderRadius.circular(10 * s),
              border: Border.all(color: DuelTheme.brass, width: 1.4 * s),
              boxShadow: [
                BoxShadow(
                  color: DuelTheme.brass.withValues(alpha: 0.25),
                  blurRadius: 28 * s,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          var index = 0;
                          index < actions.length;
                          index++
                        ) ...[
                          Tooltip(
                            message: actions[index].summary ?? '',
                            triggerMode: TooltipTriggerMode.longPress,
                            waitDuration: const Duration(milliseconds: 350),
                            child: TextButton(
                              key: ValueKey('action-$index'),
                              onPressed: actions[index].onTap,
                              style: TextButton.styleFrom(
                                minimumSize: Size(44 * s, tapHeight),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12 * s,
                                ),
                                foregroundColor: Colors.white,
                                backgroundColor: DuelTheme.panelHigh,
                                side: const BorderSide(
                                  color: DuelTheme.panelBorder,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6 * s),
                                ),
                                textStyle: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: (14 * s).clamp(12.0, 20.0),
                                ),
                              ),
                              child: Text(
                                actions[index].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (index != actions.length - 1)
                            SizedBox(height: 8 * s),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (onDismiss == null) return menu;
    return TapRegion(
      key: const ValueKey('phase-action-menu'),
      enabled: true,
      consumeOutsideTaps: true,
      onTapOutside: (_) => onDismiss?.call(),
      child: menu,
    );
  }
}

double menuWidthFor(DuelRoomLayoutSpec spec) =>
    (spec.safeRect.width - spec.pagePadding * 2)
        .clamp(
          0,
          (spec.profile == DuelViewport.phone ? 176 : 220) * spec.actionScale,
        )
        .toDouble();

@Preview(name: 'ActionMenu', size: Size(240, 200), brightness: Brightness.dark)
Widget actionMenuPreview() => ActionMenu(
  actions: const [
    ActionMenuEntry(label: '攻击', onTap: _noop),
    ActionMenuEntry(label: '守备表示', onTap: _noop),
    ActionMenuEntry(label: '发动效果', onTap: _noop),
  ],
);

void _noop() {}
