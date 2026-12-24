import 'package:flutter/material.dart';

import '../deck_theme.dart';

/// 窄窗口将搜索与筛选分行，宽度足够时在一行中共享剩余空间。
class DeckToolbar extends StatelessWidget {
  const DeckToolbar({
    super.key,
    required this.search,
    required this.filters,
    this.action,
  });
  final Widget search;
  final Widget filters;
  final Widget? action;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final stacked =
          bounds.maxWidth < 600 ||
          MediaQuery.textScalerOf(context).scale(14) > 18;
      final field = Row(
        children: [
          Expanded(child: search),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ],
      );
      final choices = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        primary: false,
        child: filters,
      );
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [field, const SizedBox(height: 6), choices],
        );
      }
      return Row(
        children: [
          Expanded(child: choices),
          const SizedBox(width: 12),
          SizedBox(
            width: (bounds.maxWidth * .5).clamp(
              0.0,
              action == null ? 360.0 : 460.0,
            ),
            child: field,
          ),
        ],
      );
    },
  );
}

class DeckFilter extends StatelessWidget {
  const DeckFilter({
    super.key,
    required this.label,
    this.compact = false,
    required this.selected,
    required this.onPressed,
  });
  final bool compact;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: selected
            ? DeckCenterTheme.cyan
            : DeckCenterTheme.muted,
        padding: EdgeInsets.symmetric(horizontal: compact ? 2 : 12),
        minimumSize: const Size(56, 40),
        visualDensity: VisualDensity.compact,
        backgroundColor: selected ? DeckCenterTheme.panelActive : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}
