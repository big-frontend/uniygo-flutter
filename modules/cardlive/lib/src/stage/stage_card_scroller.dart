import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// 卡片栏共享的桌面/触屏滚动：滚轮、触控板、鼠标拖动和可拖动滚动条。
class StageCardScroller extends StatefulWidget {
  const StageCardScroller({
    super.key,
    required this.scrollDirection,
    required this.padding,
    required this.itemCount,
    required this.itemBuilder,
    required this.separatorBuilder,
  });
  final Axis scrollDirection;
  final EdgeInsets padding;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final IndexedWidgetBuilder separatorBuilder;
  @override
  State<StageCardScroller> createState() => _StageCardScrollerState();
}

class _StageCardScrollerState extends State<StageCardScroller> {
  final _controller = ScrollController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context).copyWith(
      scrollbars: false,
      dragDevices: {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      },
    ),
    child: Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      interactive: true,
      scrollbarOrientation: widget.scrollDirection == Axis.horizontal
          ? ScrollbarOrientation.bottom
          : ScrollbarOrientation.right,
      child: Listener(
        onPointerSignal: (event) {
          if (widget.scrollDirection != Axis.horizontal ||
              event is! PointerScrollEvent ||
              !_controller.hasClients) {
            return;
          }
          final delta = event.scrollDelta.dx.abs() > event.scrollDelta.dy.abs()
              ? event.scrollDelta.dx
              : event.scrollDelta.dy;
          final position = _controller.position;
          final target = (_controller.offset + delta).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          );
          if (target == _controller.offset) return;
          GestureBinding.instance.pointerSignalResolver.register(
            event,
            (_) => _controller.jumpTo(target),
          );
        },
        child: ListView.separated(
          controller: _controller,
          primary: false,
          scrollDirection: widget.scrollDirection,
          padding: widget.padding,
          itemCount: widget.itemCount,
          itemBuilder: widget.itemBuilder,
          separatorBuilder: widget.separatorBuilder,
        ),
      ),
    ),
  );
}
