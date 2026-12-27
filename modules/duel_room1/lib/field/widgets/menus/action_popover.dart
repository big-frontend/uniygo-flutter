import 'package:flutter/material.dart';

import 'package:duel_room1/duel_room_layout.dart';
import 'action_menu.dart';
import 'package:biz/duel/states/action_menu_state.dart';
import 'package:duel_room1/theme/duel_theme.dart';

class ActionPopover extends StatelessWidget {
  final List<ActionMenuEntry> actions;

  /// 锚点在 popover 坐标系内的 x 位置（用于对齐底部箭头）。
  /// 为空时箭头居中。
  final double? arrowDx;

  const ActionPopover({super.key, required this.actions, this.arrowDx});

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();

    final spec = DuelRoomLayoutSpec.resolve(
      DuelRoomLayout.of(context).viewport,
      EdgeInsets.zero,
    );
    final s = spec.actionScale;
    final menuWidth = menuWidthFor(spec);
    if (menuWidth <= 0) return const SizedBox.shrink();

    final arrowWidth = menuWidth.clamp(0.0, 26.0 * s).toDouble();
    final arrowDx = this.arrowDx;
    final arrowLeft = arrowDx == null
        ? (menuWidth - arrowWidth) / 2
        : (arrowDx - arrowWidth / 2)
              .clamp(0.0, menuWidth - arrowWidth)
              .toDouble();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ActionMenu(actions: actions),
        Transform.translate(
          offset: Offset(arrowLeft.toDouble(), -1),
          child: CustomPaint(
            size: Size(arrowWidth, 16 * s),
            painter: _PopoverArrowPainter(),
          ),
        ),
      ],
    );
  }
}

class _PopoverArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = DuelTheme.panelGlass;
    final border = Paint()
      ..color = DuelTheme.brass
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final path = Path()
      ..moveTo(size.width / 2, size.height)
      ..lineTo(0, 0)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, paint);
    canvas.drawPath(path, border);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
