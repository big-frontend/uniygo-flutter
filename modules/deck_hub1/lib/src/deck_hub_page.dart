import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'deck_square/deck_square_page.dart';
import 'deck_theme.dart';
import 'historical/historical_deck.dart';
import 'historical/historical_decks_page.dart';
import 'widgets/deck_navigation.dart';
import 'my_decks/my_decks_controller.dart';
import 'my_decks/my_decks_page.dart';

class DeckHubPage extends StatelessWidget {
  const DeckHubPage({
    super.key,
    this.myDecksPage,
    this.marketPage,
    this.championPage,
    this.environment408Page,
    this.environment1103Page,
    this.environment1209Page,
    this.characterPage,
    this.onNewDeck,
  });

  final Widget? myDecksPage;
  final Widget? marketPage;
  final Widget? championPage;
  final Widget? environment408Page;
  final Widget? environment1103Page;
  final Widget? environment1209Page;
  final Widget? characterPage;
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
  final _opened = <int>{0};

  void _selectTab(int index) {
    if (_tab == index) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _tab = index;
      _opened.add(index);
    });
    if (index == 0 && widget.pages.myDecksPage == null) {
      ref.read(myDecksControllerProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) => DeckNavigation(
    index: _tab,
    onSelect: _selectTab,
    child: LayoutBuilder(
      builder: (context, bounds) {
        final layout = DeckLayout(bounds);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (layout.hasRail)
              DeckRail(
                index: _tab,
                width: layout.railWidth,
                onSelect: _selectTab,
                onBack: Navigator.canPop(context)
                    ? () => Navigator.maybePop(context)
                    : null,
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _navigation(context, layout),
                  Expanded(
                    child: IndexedStack(
                      sizing: StackFit.expand,
                      index: _tab,
                      children: [
                        widget.pages.myDecksPage ?? const MyDecksPage(),
                        if (_opened.contains(1))
                          widget.pages.marketPage ?? const DeckSquarePage()
                        else
                          const SizedBox.shrink(),
                        if (_opened.contains(2))
                          widget.pages.championPage ??
                              const HistoricalDecksPage(
                                category: HistoricalDeckCategory.champion,
                              )
                        else
                          const SizedBox.shrink(),
                        if (_opened.contains(3))
                          widget.pages.environment408Page ??
                              const HistoricalDecksPage(
                                category: HistoricalDeckCategory.environment408,
                              )
                        else
                          const SizedBox.shrink(),
                        if (_opened.contains(4))
                          widget.pages.environment1103Page ??
                              const HistoricalDecksPage(
                                category:
                                    HistoricalDeckCategory.environment1103,
                              )
                        else
                          const SizedBox.shrink(),
                        if (_opened.contains(5))
                          widget.pages.environment1209Page ??
                              const HistoricalDecksPage(
                                category:
                                    HistoricalDeckCategory.environment1209,
                              )
                        else
                          const SizedBox.shrink(),
                        if (_opened.contains(6))
                          widget.pages.characterPage ??
                              const HistoricalDecksPage(
                                category: HistoricalDeckCategory.character,
                              )
                        else
                          const SizedBox.shrink(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _navigation(BuildContext context, DeckLayout layout) {
    final compact =
        layout.narrow ||
        layout.bounds.maxWidth <
            380 + MediaQuery.textScalerOf(context).scale(430);
    // 页签较多，窄一些的顶栏放不下图标，改用纯文字页签避免溢出。
    final tabIcons = !compact && layout.bounds.maxWidth >= 1160;
    final create = Tooltip(
      message: '新建卡组',
      child: FilledButton(
        key: const ValueKey('new-deck-button'),
        style: FilledButton.styleFrom(
          padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 16),
          minimumSize: const Size(42, 40),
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
    if (layout.hasRail) {
      return Padding(
        key: const Key('deck-hub-header'),
        padding: EdgeInsets.fromLTRB(layout.inset, 16, layout.inset, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                deckHubTabs[_tab].title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DeckCenterTheme.textStyle(24, weight: FontWeight.w800),
              ),
            ),
            if (_tab == 0) create else const SizedBox(height: 48),
          ],
        ),
      );
    }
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
    Widget tab(int i) {
      final spec = deckHubTabs[i];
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
            key: spec.key,
            borderRadius: BorderRadius.circular(10),
            onTap: () => _selectTab(i),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 0 : (tabIcons ? 10 : 8),
                vertical: 10,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (tabIcons) ...[
                    Icon(spec.icon, color: color, size: 20),
                    const SizedBox(width: 9),
                  ],
                  Flexible(
                    child: Text(
                      spec.title,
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

    final tabs = [for (var i = 0; i < deckHubTabs.length; i++) tab(i)];
    return Material(
      key: const ValueKey('deck-hub-header'),
      color: DeckCenterTheme.panel,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : layout.inset,
          vertical: layout.short ? 4 : 10,
        ),
        child: Row(
          children: [
            if (compact) back else brand,
            for (var i = 0; i < tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              if (compact)
                Expanded(child: tabs[i])
              else
                Flexible(
                  fit: FlexFit.loose,
                  flex: deckHubTabs[i].title.length,
                  child: tabs[i],
                ),
            ],
            if (!compact) const Spacer(),
            const SizedBox(width: 6),
            if (_tab == 0) create else SizedBox(width: compact ? 42 : 118),
          ],
        ),
      ),
    );
  }
}
