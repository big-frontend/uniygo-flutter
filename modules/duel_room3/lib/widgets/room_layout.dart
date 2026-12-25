import 'package:flutter/material.dart';

/// 只使用 SafeArea 内可用空间。短窗口即使很宽，也优先给牌桌和操作留高度。
enum RoomLayout {
  compact,
  regular,
  wide;

  static RoomLayout of(BoxConstraints box) {
    if (box.maxHeight < 500 || box.maxWidth < 900) return compact;
    if (box.maxWidth >= 1200 && box.maxHeight >= 620) return wide;
    return regular;
  }

  bool get dense => this == compact;
  double get gap => switch (this) {
    compact => 8,
    regular => 16,
    wide => 24,
  };
  double get inset => switch (this) {
    compact => 10,
    regular => 24,
    wide => 36,
  };
  double get barHeight => switch (this) {
    compact => 48,
    regular => 56,
    wide => 64,
  };
}

/// 房间内过渡只展示新内容，旧面板即时退出命中测试。
class RoomReveal extends StatelessWidget {
  const RoomReveal({
    super.key,
    required this.child,
    this.from = const Offset(0, .04),
  });
  final Widget child;
  final Offset from;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180),
    curve: Curves.easeOutCubic,
    builder: (_, value, child) => FractionalTranslation(
      translation: from * (1 - value),
      child: Opacity(opacity: value, child: child),
    ),
    child: child,
  );
}
