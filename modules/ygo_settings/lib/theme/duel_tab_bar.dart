import 'package:flutter/material.dart';

import 'duel_theme.dart';

/// 底栏页签项：业务只提供值、文案与可选测试键。
class DuelTabItem<T> {
  const DuelTabItem({required this.value, required this.label, this.key});

  final T value;
  final String label;
  final Key? key;
}

/// 基于 Material [TabBar] 封装的底栏页签。
///
/// 保留 Duel 配色：选中 [DuelColors.accent]、未选中 [DuelColors.textMuted]，
/// 指示器为按文字宽度的 2px 下划线；无分隔线、无水波纹。
/// 选中项由外部 [selected] 控制，点击页签回调 [onSelected]。
class DuelTabBar<T> extends StatefulWidget {
  const DuelTabBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.fontSize = 12,
    this.tabHeight = 28,
    this.labelPadding = const EdgeInsets.symmetric(horizontal: 10),
    this.tabAlignment = TabAlignment.start,
  });

  final List<DuelTabItem<T>> items;
  final T selected;
  final ValueChanged<T> onSelected;

  /// 页签文字字号。
  final double fontSize;

  /// 单个页签高度（含文字垂直居中）。
  final double tabHeight;

  /// 页签文字左右内边距。
  final EdgeInsetsGeometry labelPadding;

  /// 页签对齐方式，配合 `isScrollable` 使用；默认靠左，靠右摆放由外层定位。
  final TabAlignment tabAlignment;

  @override
  State<DuelTabBar<T>> createState() => _DuelTabBarState<T>();
}

class _DuelTabBarState<T> extends State<DuelTabBar<T>>
    with SingleTickerProviderStateMixin {
  late TabController _controller;

  int get _selectedIndex {
    final index = widget.items.indexWhere(
      (item) => item.value == widget.selected,
    );
    return index < 0 ? 0 : index;
  }

  @override
  void initState() {
    super.initState();
    _controller = TabController(
      length: widget.items.length,
      vsync: this,
      initialIndex: _selectedIndex,
    );
  }

  @override
  void didUpdateWidget(covariant DuelTabBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.length != widget.items.length) {
      _controller.dispose();
      _controller = TabController(
        length: widget.items.length,
        vsync: this,
        initialIndex: _selectedIndex,
      );
      return;
    }
    final index = _selectedIndex;
    if (_controller.index != index) {
      _controller.index = index;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TabBar(
    controller: _controller,
    isScrollable: true,
    tabAlignment: widget.tabAlignment,
    padding: EdgeInsets.zero,
    labelPadding: widget.labelPadding,
    labelColor: DuelColors.accent,
    unselectedLabelColor: DuelColors.textMuted,
    labelStyle: DuelType.sans(widget.fontSize),
    unselectedLabelStyle: DuelType.sans(widget.fontSize),
    indicator: const UnderlineTabIndicator(
      borderSide: BorderSide(color: DuelColors.accent, width: 2),
    ),
    indicatorSize: TabBarIndicatorSize.label,
    dividerColor: Colors.transparent,
    dividerHeight: 0,
    splashFactory: NoSplash.splashFactory,
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    onTap: (index) => widget.onSelected(widget.items[index].value),
    tabs: [
      for (final item in widget.items)
        Tab(key: item.key, height: widget.tabHeight, text: item.label),
    ],
  );
}
