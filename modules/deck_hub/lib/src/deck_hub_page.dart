import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'deck_square/deck_square_page.dart';
import 'deck_theme.dart';
import 'my_decks/my_decks_controller.dart';
import 'my_decks/my_decks_page.dart';

/// 卡组中心壳页。设计顺序固定为「我的卡组 / 卡组市场」。
class DeckHubPage extends StatelessWidget {
  const DeckHubPage({
    super.key,
    this.myDecksPage,
    this.marketPage,
    this.onNewDeck,
  });

  /// 测试/宿主可替换内容，生产环境使用真实页面。
  final Widget? myDecksPage;
  final Widget? marketPage;
  final VoidCallback? onNewDeck;

  @override
  Widget build(BuildContext context) => ProviderScope(
    child: _DeckHubView(
      myDecksPage: myDecksPage,
      marketPage: marketPage,
      onNewDeck: onNewDeck,
    ),
  );
}

class _DeckHubView extends ConsumerStatefulWidget {
  const _DeckHubView({this.myDecksPage, this.marketPage, this.onNewDeck});

  final Widget? myDecksPage;
  final Widget? marketPage;
  final VoidCallback? onNewDeck;

  @override
  ConsumerState<_DeckHubView> createState() => _DeckHubViewState();
}

class _DeckHubViewState extends ConsumerState<_DeckHubView> {
  int _tab = 0;

  void _selectTab(int index) {
    if (_tab == index) return;
    setState(() => _tab = index);
    if (index == 0 && widget.myDecksPage == null) {
      ref.read(myDecksControllerProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: DeckCenterTheme.background,
    body: DeckDesignCanvas(
      child: ColoredBox(
        color: DeckCenterTheme.background,
        child: Stack(
          children: [
            Column(
              children: [
                _HubHeader(selectedIndex: _tab, onSelect: _selectTab),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    children: [
                      widget.myDecksPage ?? const MyDecksPage(),
                      widget.marketPage ?? const DeckSquarePage(),
                    ],
                  ),
                ),
              ],
            ),
            if (_tab == 0)
              Positioned(
                right: 24,
                bottom: 24,
                child: FloatingActionButton(
                  key: const ValueKey('new-deck-button'),
                  onPressed:
                      widget.onNewDeck ??
                      () => MyDecksPage.createDeck(context, ref),
                  backgroundColor: DeckCenterTheme.cyan,
                  foregroundColor: DeckCenterTheme.background,
                  shape: const CircleBorder(),
                  tooltip: '新建卡组',
                  child: const Icon(Icons.add),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _HubHeader extends StatelessWidget {
  const _HubHeader({required this.selectedIndex, required this.onSelect});

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('deck-hub-header'),
    height: 45,
    child: Stack(
      children: [
        Positioned(
          left: 12,
          top: 0,
          bottom: 0,
          child: Row(
            children: [
              InkWell(
                key: const ValueKey('deck-hub-back'),
                onTap: () => Navigator.maybePop(context),
                child: const SizedBox(
                  width: 26,
                  child: Center(
                    child: Icon(
                      Icons.arrow_back,
                      size: 13,
                      color: DeckCenterTheme.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 9,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _TopTab(
                key: const ValueKey('my-decks-tab'),
                label: '我的卡组',
                selected: selectedIndex == 0,
                onTap: () => onSelect(0),
              ),
              const SizedBox(width: 8),
              _TopTab(
                key: const ValueKey('deck-market-tab'),
                label: '卡组市场',
                selected: selectedIndex == 1,
                onTap: () => onSelect(1),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TopTab extends StatelessWidget {
  const _TopTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? DeckCenterTheme.panelActive : DeckCenterTheme.panelAlt,
    borderRadius: BorderRadius.circular(3),
    child: InkWell(
      onTap: onTap,
      child: Container(
        width: 104,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(
            color: selected ? DeckCenterTheme.cyan : DeckCenterTheme.border,
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          label,
          style: DeckCenterTheme.textStyle(
            9,
            color: selected ? DeckCenterTheme.cyan : DeckCenterTheme.muted,
          ),
        ),
      ),
    ),
  );
}
