import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../deck_theme.dart';
import '../widgets/deck_detail_page.dart';
import '../widgets/deck_navigation.dart';
import '../widgets/deck_tile.dart';
import '../widgets/deck_toolbar.dart';
import 'historical_deck.dart';

/// 历代卡组页：只读展示单个归档分类（历年冠亚季军卡组 / 环境卡组），可保存到本地。
/// 环境按子分组（人气 / 经典 / 竞技）再筛选。
class HistoricalDecksPage extends StatefulWidget {
  const HistoricalDecksPage({
    super.key,
    this.category = HistoricalDeckCategory.champion,
  });

  final HistoricalDeckCategory category;

  @override
  State<HistoricalDecksPage> createState() => _HistoricalDecksPageState();
}

class _HistoricalDecksPageState extends State<HistoricalDecksPage> {
  late Future<List<HistoricalDeck>> _decks = HistoricalDeckArchive.load(
    only: widget.category,
  );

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
                  _decks = HistoricalDeckArchive.load(only: widget.category);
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
      final category = widget.category;
      return HistoricalDecksContent(
        decks: decks,
        showGroups: HistoricalDeck.characterEnvironments.contains(category),
        showCharacters: category == HistoricalDeckCategory.character,
        showRanks: category == HistoricalDeckCategory.champion,
      );
    },
  );
}

class HistoricalDecksContent extends StatefulWidget {
  const HistoricalDecksContent({
    super.key,
    required this.decks,
    this.showGroups = false,
    this.showCharacters = false,
    this.showRanks = false,
  });

  final List<HistoricalDeck> decks;

  /// 是否展示 环境子分组筛选（人气 / 经典 / 竞技）。
  final bool showGroups;
  final bool showCharacters;

  /// 是否展示冠亚季军名次筛选（全部 / 冠军 / 亚军 / 季军）。
  final bool showRanks;

  @override
  State<HistoricalDecksContent> createState() => _HistoricalDecksContentState();
}

class _HistoricalDecksContentState extends State<HistoricalDecksContent> {
  final _search = TextEditingController();
  EnvironmentDeckGroup? _group;
  HistoricalDeckCategory _environment = HistoricalDeckCategory.environment408;
  HistoricalDeckRank? _rank;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    HistoricalDeckRank rankOf(HistoricalDeck d) =>
        d.rank ?? HistoricalDeckRank.champion;
    final visible = widget.decks
        .where(
          (d) =>
              (!widget.showCharacters ||
                  d.characterEnvironment == _environment) &&
              (!widget.showGroups || _group == null || d.group == _group) &&
              (!widget.showRanks || _rank == null || rankOf(d) == _rank) &&
              d.name.toLowerCase().contains(query),
        )
        .toList();
    final empty = widget.decks.isEmpty;
    int count(EnvironmentDeckGroup? group) =>
        widget.decks.where((d) => group == null || d.group == group).length;
    int rankCount(HistoricalDeckRank? rank) =>
        widget.decks.where((d) => rank == null || rankOf(d) == rank).length;
    Widget filter(EnvironmentDeckGroup? group, String label, int total) =>
        DeckFilter(
          key: Key('historical-filter-${group?.name ?? 'all'}'),
          label: '$label  $total',
          selected: _group == group,
          onPressed: () => setState(() => _group = group),
        );
    Widget rankFilter(HistoricalDeckRank? rank, String label, int total) =>
        DeckFilter(
          key: Key('historical-rank-filter-${rank?.name ?? 'all'}'),
          label: '$label  $total',
          selected: _rank == rank,
          onPressed: () => setState(() => _rank = rank),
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
                        hintText: '搜索卡组',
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
                    filters: widget.showCharacters
                        ? Row(
                            children: [
                              for (final env
                                  in HistoricalDeck.characterEnvironments)
                                DeckFilter(
                                  key: Key('character-filter-${env.directory}'),
                                  label: env.label,
                                  selected: _environment == env,
                                  onPressed: () =>
                                      setState(() => _environment = env),
                                ),
                            ],
                          )
                        : widget.showGroups
                        ? Row(
                            children: [
                              filter(null, '全部', count(null)),
                              for (final group in EnvironmentDeckGroup.values)
                                filter(group, group.label, count(group)),
                            ],
                          )
                        : widget.showRanks
                        ? Row(
                            children: [
                              rankFilter(null, '全部', rankCount(null)),
                              for (final rank in HistoricalDeckRank.values)
                                rankFilter(rank, rank.label, rankCount(rank)),
                            ],
                          )
                        : const SizedBox.shrink(),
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
                        empty ? '暂无历史卡组' : '未找到匹配的卡组',
                        style: DeckCenterTheme.textStyle(
                          16,
                          color: DeckCenterTheme.body,
                        ),
                      ),
                      if (!empty)
                        TextButton(
                          onPressed: () => setState(() {
                            _search.clear();
                            _group = null;
                            _rank = null;
                          }),
                          child: Text(widget.showCharacters ? '清空搜索' : '查看全部'),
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
    final rank = deck.category == HistoricalDeckCategory.champion
        ? (deck.rank ?? HistoricalDeckRank.champion)
        : deck.rank;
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
        deck.badge,
        style: DeckCenterTheme.textStyle(
          11,
          weight: FontWeight.w600,
          color: switch (rank) {
            HistoricalDeckRank.champion => DeckCenterTheme.gold,
            HistoricalDeckRank.runnerUp => DeckCenterTheme.silver,
            HistoricalDeckRank.third => DeckCenterTheme.bronze,
            null => DeckCenterTheme.cyan,
          },
        ),
      ),
      subtitle: Text(
        '主 ${deck.deck.mainCount}  ·  额外 ${deck.deck.extraCount}  ·  副 ${deck.deck.sideCount}',
      ),
    );
  }
}
