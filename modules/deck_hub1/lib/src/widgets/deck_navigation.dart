import 'package:flutter/material.dart';

import '../deck_theme.dart';

/// 卡组中心的页签，侧栏与顶栏共用同一份顺序、标题和键值。
class DeckHubTab {
  const DeckHubTab({
    required this.key,
    required this.title,
    required this.icon,
  });

  final Key key;
  final String title;
  final IconData icon;
}

const deckHubTabs = <DeckHubTab>[
  DeckHubTab(
    key: Key('my-decks-tab'),
    title: '我的卡组',
    icon: Icons.layers_outlined,
  ),
  DeckHubTab(
    key: Key('deck-market-tab'),
    title: '卡组市场',
    icon: Icons.explore_outlined,
  ),
  DeckHubTab(
    key: Key('deck-champion-tab'),
    title: '历年冠亚季军',
    icon: Icons.emoji_events_outlined,
  ),
  DeckHubTab(
    key: Key('deck-env408-tab'),
    title: '408环境',
    icon: Icons.history_edu_outlined,
  ),
  DeckHubTab(
    key: Key('deck-env1103-tab'),
    title: '1103环境',
    icon: Icons.history_edu_outlined,
  ),
  DeckHubTab(
    key: Key('deck-env1209-tab'),
    title: '1209环境',
    icon: Icons.history_edu_outlined,
  ),
  DeckHubTab(
    key: Key('deck-character-tab'),
    title: '角色卡组',
    icon: Icons.groups_outlined,
  ),
];

/// 把卡组中心的导航带到子路由，独立打开的编辑器仍由原入口负责返回。
class DeckNavigation extends InheritedWidget {
  const DeckNavigation({
    super.key,
    required this.index,
    required this.onSelect,
    required super.child,
  });

  final int index;
  final ValueChanged<int> onSelect;

  static Future<void> push(BuildContext context, Widget page) async {
    final hub = context.getInheritedWidgetOfExactType<DeckNavigation>();
    await Navigator.of(context).push(
      MaterialPageRoute<Object?>(
        builder: (context) {
          if (hub == null) return page;
          return Theme(
            data: DeckCenterTheme.theme,
            child: LayoutBuilder(
              builder: (context, bounds) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (DeckLayout(bounds).hasRail)
                    DeckRail(
                      index: hub.index,
                      onSelect: (index) {
                        hub.onSelect(index);
                        Navigator.of(context).maybePop();
                      },
                    ),
                  Expanded(child: page),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  bool updateShouldNotify(DeckNavigation oldWidget) =>
      index != oldWidget.index || onSelect != oldWidget.onSelect;
}

class DeckRail extends StatelessWidget {
  const DeckRail({
    super.key,
    required this.index,
    this.width = DeckLayout.compactRailWidth,
    required this.onSelect,
    this.onBack,
  });

  final int index;
  final double width;
  bool get expanded => width > DeckLayout.compactRailWidth;
  final ValueChanged<int> onSelect;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    Widget item(int i, DeckHubTab tab) {
      final active = index == i;
      final color = active ? DeckCenterTheme.cyan : DeckCenterTheme.muted;
      final symbol = Icon(tab.icon, size: 22, color: color);
      final text = Text(
        tab.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DeckCenterTheme.textStyle(
          expanded ? 15 : 11,
          color: color,
          weight: active ? FontWeight.w700 : FontWeight.w500,
        ),
      );
      return Semantics(
        button: true,
        selected: active,
        child: Material(
          color: active ? DeckCenterTheme.panelActive : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: tab.key,
            borderRadius: BorderRadius.circular(10),
            onTap: () => onSelect(i),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: expanded ? 16 : 2,
                vertical: 14,
              ),
              child: expanded
                  ? Row(
                      children: [
                        symbol,
                        const SizedBox(width: 12),
                        Expanded(child: text),
                      ],
                    )
                  : Column(children: [symbol, const SizedBox(height: 6), text]),
            ),
          ),
        ),
      );
    }

    return Container(
      key: const Key('deck-hub-rail'),
      width: width,
      decoration: const BoxDecoration(
        color: DeckCenterTheme.panel,
        border: Border(right: BorderSide(color: DeckCenterTheme.border)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: expanded ? 14 : 8,
        vertical: 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 44,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.style_rounded,
                  color: DeckCenterTheme.cyan,
                  size: 30,
                ),
                if (expanded) ...[
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      '卡组中心',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckCenterTheme.textStyle(
                        20,
                        weight: FontWeight.w800,
                        spacing: 1,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 34, color: DeckCenterTheme.border),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < deckHubTabs.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    item(i, deckHubTabs[i]),
                  ],
                ],
              ),
            ),
          ),
          if (onBack != null) ...[
            const Divider(height: 24, color: DeckCenterTheme.border),
            if (expanded)
              TextButton.icon(
                key: const Key('deck-hub-back'),
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('返回'),
              )
            else
              IconButton(
                key: const Key('deck-hub-back'),
                tooltip: '返回',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
          ],
        ],
      ),
    );
  }
}
