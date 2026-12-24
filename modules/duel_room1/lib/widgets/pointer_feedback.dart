import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemMouseCursor;

/// 平台无关的可点击鼠标指针反馈：桌面/Web 显示手型，触控端不会触发 hover。
class ClickableCursor extends StatelessWidget {
  final Widget child;
  final SystemMouseCursor cursor;

  const ClickableCursor({
    super.key,
    required this.child,
    this.cursor = SystemMouseCursors.click,
  });

  @override
  Widget build(BuildContext context) =>
      MouseRegion(cursor: cursor, child: child);
}

/// 平台无关的悬停高亮：触控端没有 hover 事件，不会触发高亮。
class HoverHighlight extends StatefulWidget {
  final Widget child;
  final Color hoverColor;

  const HoverHighlight({
    super.key,
    required this.child,
    this.hoverColor = const Color(0x0DFFFFFF),
  });

  @override
  State<HoverHighlight> createState() => _HoverHighlightState();
}

class _HoverHighlightState extends State<HoverHighlight> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        color: _hovering ? widget.hoverColor : Colors.transparent,
        child: widget.child,
      ),
    );
  }
}
