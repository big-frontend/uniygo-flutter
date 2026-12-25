import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

/// 根导航上的房间对话框没有页面的缩放层。长内容单独滚动，操作始终留在底部。
class RoomDialog extends StatelessWidget {
  const RoomDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
  });

  final Widget title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).shortestSide < 480;
    final padding = compact ? 12.0 : 22.0;
    return AlertDialog(
      scrollable: true,
      backgroundColor: HudTheme.panelBg,
      surfaceTintColor: Colors.transparent,
      shape: BeveledRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: HudTheme.panelBorder),
      ),
      insetPadding: EdgeInsets.all(padding),
      titlePadding: EdgeInsets.fromLTRB(padding, padding, padding, 0),
      contentPadding: EdgeInsets.fromLTRB(padding, 12, padding, 8),
      titleTextStyle: HudTheme.title,
      contentTextStyle: HudTheme.body,
      title: title,
      content: content,
      actionsPadding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      actions: actions,
    );
  }
}
