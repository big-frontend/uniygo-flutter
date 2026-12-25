import 'dart:math' as math;

import 'package:biz/replay/replay_playback.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/duel_theme.dart';
import 'replay_controls.dart';

/// 可自由拖动的回放控制器，初始停靠左侧中部，避开上下手牌。
class ReplayControlsOverlay extends StatefulWidget {
  const ReplayControlsOverlay({
    super.key,
    required this.playback,
    this.onRestart,
    this.onClose,
  });

  final ReplayPlayback playback;
  final VoidCallback? onRestart;
  final VoidCallback? onClose;

  @override
  State<ReplayControlsOverlay> createState() => _ReplayControlsOverlayState();
}

class _ReplayControlsOverlayState extends State<ReplayControlsOverlay> {
  final _panelKey = GlobalKey();
  Offset? _offset;

  void _drag(DragUpdateDetails details, Size viewport) {
    final panel = _panelKey.currentContext?.findRenderObject();
    if (panel is! RenderBox || !panel.hasSize) return;
    final current = _panelOffset(viewport, panel.size, _offset);
    setState(() {
      _offset = _panelOffset(viewport, panel.size, current + details.delta);
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.all(12),
    child: LayoutBuilder(
      builder: (context, constraints) => CustomSingleChildLayout(
        delegate: _ReplayControlsLayout(_offset),
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: GestureDetector(
            key: _panelKey,
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onPanUpdate: (details) => _drag(details, constraints.biggest),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ReplayControlsBar(
                playback: widget.playback,
                onRestart: widget.onRestart,
                onClose: widget.onClose,
                leading: Tooltip(
                  message: '拖动回放控制器',
                  child: SizedBox(
                    width: 20,
                    height: 32,
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      size: 18,
                      color: DuelTheme.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Offset _panelOffset(Size viewport, Size panel, Offset? requested) {
  final maxX = math.max(0.0, viewport.width - panel.width);
  final maxY = math.max(0.0, viewport.height - panel.height);
  final position = requested ?? Offset(0, maxY / 2);
  return Offset(position.dx.clamp(0.0, maxX), position.dy.clamp(0.0, maxY));
}

/// 以实际子组件尺寸定位；窗口缩小或控制条宽度变化时也不会移出屏幕。
class _ReplayControlsLayout extends SingleChildLayoutDelegate {
  const _ReplayControlsLayout(this.offset);

  final Offset? offset;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      _panelOffset(size, childSize, offset);

  @override
  bool shouldRelayout(_ReplayControlsLayout oldDelegate) =>
      oldDelegate.offset != offset;
}
