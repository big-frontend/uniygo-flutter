import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../deck_theme.dart';
import '../widgets/deck_detail_page.dart';
import '../widgets/deck_navigation.dart';
import '../widgets/deck_tile.dart';
import '../widgets/deck_toolbar.dart';
import 'historical_deck.dart';

/// 历代卡组页：只读展示 assets 归档的冠军卡组与 408 环境卡组，可保存到本地。
class HistoricalDecksPage extends StatefulWidget {
  const HistoricalDecksPage({super.key});

  @override
  State<HistoricalDecksPage> createState() => _HistoricalDecksPageState();
}

class _HistoricalDecksPageState extends State<HistoricalDecksPage> {
  late Future<List<HistoricalDeck>> _decks = HistoricalDeckArchive.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<List<HistoricalDeck>>(
    future: _decks,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '加载失败：${snapshot.error}',
                style: DeckCenterTheme.textStyle(
                  14,
                  color: DeckCenterTheme.muted,
                ),
              ),
              TextButton(
                key: const ValueKey('historical-retry'),
                onPressed: () => setState(() {
                  _decks = HistoricalDeckArchive.load();
                }),
                child: const Text('重试'),
              ),
            ],
          ),
        );
      }
      final decks = snapshot.data;
      if (decks == null) {
        return const Center(
          child: CircularProgressIndicator(
            color: DeckCenterTheme.cyan,
            strokeWidth: 2,
          ),
        );
      }
      return HistoricalDecksContent(decks: decks);
    },
  );
}

class HistoricalDecksContent extends StatefulWidget {
  const HistoricalDecksContent({super.key, required this.decks});
  final List<HistoricalDeck> decks;

  @override
  State<HistoricalDecksContent> createState() => _HistoricalDecksContentState();
}

class _HistoricalDecksContentState extends State<HistoricalDecksContent> {
  final _search = TextEditingController();
  HistoricalDeckCategory? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final visible = widget.decks
        .where(
          (d) =>
              (_category == null || d.category == _category) &&
              d.name.toLowerCase().contains(query),
        )
        .toList();
    final empty = widget.decks.isEmpty;
    int count(HistoricalDeckCategory? category) => widget.decks
        .where((d) => category == null || d.category == category)
        .length;
    Widget filter(HistoricalDeckCategory? category, String label, int total) =>
        DeckFilter(
          key: Key('historical-filter-${category?.name ?? 'all'}'),
          label: '$label  $total',
          selected: _category == category,
          onPressed: () => setState(() => _category = category),
        );
    return LayoutBuilder(
      builder: (context, bounds) {
        final layout = DeckLayout(bounds);
        return CustomScrollView(
          primary: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            if (!empty)
              SliverPadding(
                padding: EdgeInsets.symmetric(
                  horizontal: layout.inset,
                  vertical: layout.short ? 8 : 16,
                ),
                sliver: SliverToBoxAdapter(
                  child: DeckToolbar(
                    search: TextField(
                      key: const Key('historical-deck-search'),
                      controller: _search,
                      style: DeckCenterTheme.textStyle(14),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: '搜索历代卡组',
                        prefixIcon: const Icon(Icons.search, size: 21),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: '清空',
                                onPressed: () => setState(_search.clear),
                                icon: const Icon(Icons.close, size: 18),
                              ),
                      ),
                    ),
                    filters: Row(
                      children: [
                        filter(null, '全部', count(null)),
                        for (final category in HistoricalDeckCategory.values)
                          filter(category, category.label, count(category)),
                      ],
                    ),
                  ),
                ),
              ),
            if (visible.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  key: const ValueKey('empty-historical-decks'),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.history_edu_outlined,
                        size: 42,
                        color: DeckCenterTheme.faint,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        empty ? '暂无历代卡组' : '未找到匹配的卡组',
                        style: DeckCenterTheme.textStyle(
                          16,
                          color: DeckCenterTheme.body,
                        ),
                      ),
                      if (!empty)
                        TextButton(
                          onPressed: () => setState(() {
                            _search.clear();
                            _category = null;
                          }),
                          child: const Text('查看全部'),
                        ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  layout.inset,
                  0,
                  layout.inset,
                  layout.inset,
                ),
                sliver: SliverGrid.builder(
                  gridDelegate: layout.grid(context),
                  itemCount: visible.length,
                  itemBuilder: (_, i) => _HistoricalDeckTile(deck: visible[i]),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _HistoricalDeckTile extends StatelessWidget {
  const _HistoricalDeckTile({required this.deck});
  final HistoricalDeck deck;

  @override
  Widget build(BuildContext context) {
    final codes = [
      ...deck.deck.mainDeck,
      ...deck.deck.extraDeck,
      ...deck.deck.sideDeck,
    ].map((c) => c.code).where((c) => c > 0).toSet().take(3).toList();
    return DeckTile(
      key: const ValueKey('historical-deck-card'),
      name: deck.name,
      codes: codes,
      onTap: () {
        final container = ProviderScope.containerOf(context, listen: false);
        DeckNavigation.push(
          context,
          UncontrolledProviderScope(
            container: container,
            child: DeckDetailDialog.local(
              deck: deck.deck,
              readOnlyLabel: deck.readOnlyLabel,
            ),
          ),
        );
      },
      badge: Text(
        deck.category.badge,
        style: DeckCenterTheme.textStyle(
          11,
          weight: FontWeight.w600,
          color: deck.category == HistoricalDeckCategory.champion
              ? DeckCenterTheme.gold
              : DeckCenterTheme.cyan,
        ),
      ),
      subtitle: Text(
        '主 ${deck.deck.mainCount}  ·  额外 ${deck.deck.extraCount}  ·  副 ${deck.deck.sideCount}',
      ),
    );
  }
}
