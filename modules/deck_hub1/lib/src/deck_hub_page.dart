import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'deck_square/deck_square_page.dart';
import 'deck_theme.dart';
import 'my_decks/my_decks_controller.dart';
import 'my_decks/my_decks_page.dart';

class DeckHubPage extends StatelessWidget {
  const DeckHubPage({
    super.key,
    this.myDecksPage,
    this.marketPage,
    this.onNewDeck,
  });

  final Widget? myDecksPage;
  final Widget? marketPage;
  final VoidCallback? onNewDeck;

  @override
  Widget build(BuildContext context) => ProviderScope(
    child: Scaffold(
      backgroundColor: DeckCenterTheme.background,
      body: DeckDesignCanvas(child: _DeckHubView(this)),
    ),
  );
}

class _DeckHubView extends ConsumerStatefulWidget {
  const _DeckHubView(this.pages);
  final DeckHubPage pages;
  @override
  ConsumerState<_DeckHubView> createState() => _DeckHubViewState();
}

class _DeckHubViewState extends ConsumerState<_DeckHubView> {
  int _tab = 0;
  bool _openedMarket = false;

  void _selectTab(int index) {
    if (_tab == index) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _tab = index;
      _openedMarket = true;
    });
    if (index == 0 && widget.pages.myDecksPage == null) {
      ref.read(myDecksControllerProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final layout = DeckLayout(bounds);
      // 同一棵 Flex 改变方向，跨断点保留输入、滚动位置与已加载的市场结果。
      return Flex(
        direction: layout.rail ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _navigation(layout),
          Expanded(
            child: IndexedStack(
              sizing: StackFit.expand,
              index: _tab,
              children: [
                widget.pages.myDecksPage ?? const MyDecksPage(),
                if (_openedMarket)
                  widget.pages.marketPage ?? const DeckSquarePage(),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _navigation(DeckLayout layout) {
    final rail = layout.rail;
    final compact =
        !rail &&
        (layout.narrow ||
            layout.bounds.maxWidth <
                340 + MediaQuery.textScalerOf(context).scale(260));
    final back = !Navigator.canPop(context)
        ? const SizedBox(
            width: 42,
            child: Icon(
              Icons.style_rounded,
              color: DeckCenterTheme.cyan,
              size: 26,
            ),
          )
        : IconButton(
            key: const ValueKey('deck-hub-back'),
            tooltip: '返回',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back_rounded, size: 21),
          );
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        back,
        Flexible(
          child: Text(
            '卡组中心',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DeckCenterTheme.textStyle(
              19,
              weight: FontWeight.w800,
              spacing: 1,
            ),
          ),
        ),
      ],
    );
    final create = Tooltip(
      message: '新建卡组',
      child: FilledButton(
        key: const ValueKey('new-deck-button'),
        style: FilledButton.styleFrom(
          padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 16),
          minimumSize: Size(42, rail ? 46 : 40),
        ),
        onPressed:
            widget.pages.onNewDeck ??
            () => MyDecksPage.createDeck(context, ref),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add_rounded, size: 22),
            if (!compact) ...[
              const SizedBox(width: 5),
              const Flexible(
                child: Text(
                  '新建卡组',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    Widget tab(int i, String title, IconData icon) {
      final selected = i == _tab;
      final color = selected ? DeckCenterTheme.cyan : DeckCenterTheme.muted;
      return Semantics(
        selected: selected,
        button: true,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? DeckCenterTheme.panelActive : Colors.transparent,
            border: Border.all(
              color: selected
                  ? DeckCenterTheme.cyan.withValues(alpha: .6)
                  : Colors.transparent,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: InkWell(
            key: ValueKey(i == 0 ? 'my-decks-tab' : 'deck-market-tab'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => _selectTab(i),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 0 : 14,
                vertical: rail ? 14 : 10,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: rail
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  if (!compact) ...[
                    Icon(icon, color: color, size: 20),
                    const SizedBox(width: 9),
                  ],
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckCenterTheme.textStyle(
                        15,
                        color: color,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final mine = tab(0, '我的卡组', Icons.layers_outlined);
    final market = tab(1, '卡组市场', Icons.explore_outlined);
    return Material(
      key: const ValueKey('deck-hub-header'),
      color: DeckCenterTheme.panel,
      child: rail
          ? SizedBox(
              key: const Key('deck-hub-rail'),
              width: 208,
              child: ListView(
                primary: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 24,
                ),
                children: [
                  brand,
                  const SizedBox(height: 32),
                  mine,
                  const SizedBox(height: 6),
                  market,
                  const Divider(height: 40, color: DeckCenterTheme.border),
                  if (_tab == 0) create,
                ],
              ),
            )
          : Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 6 : layout.inset,
                vertical: layout.short ? 4 : 10,
              ),
              child: Row(
                children: [
                  if (compact) back else ...[brand, const Spacer()],
                  if (compact) Expanded(child: mine) else mine,
                  const SizedBox(width: 4),
                  if (compact) Expanded(child: market) else market,
                  if (!compact) const Spacer(),
                  const SizedBox(width: 6),
                  if (_tab == 0)
                    create
                  else
                    SizedBox(width: compact ? 42 : 118),
                ],
              ),
            ),
    );
  }
}
