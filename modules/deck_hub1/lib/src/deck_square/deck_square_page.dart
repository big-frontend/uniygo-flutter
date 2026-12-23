import 'dart:developer' as console;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:resource_data/deck_info.dart' show DeckSummary;

import '../deck_theme.dart';
import '../widgets/deck_detail_page.dart';
import '../widgets/deck_tile.dart';
import '../widgets/deck_toolbar.dart';
import 'square_controller.dart';

class DeckSquarePage extends ConsumerStatefulWidget {
  const DeckSquarePage({super.key});

  @override
  ConsumerState<DeckSquarePage> createState() => _DeckSquarePageState();
}

class _DeckSquarePageState extends ConsumerState<DeckSquarePage> {
  late final _search = TextEditingController(
    text: ref.read(squareControllerProvider).keyword,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(squareControllerProvider);
    final controller = ref.read(squareControllerProvider.notifier);
    return LayoutBuilder(
      builder: (context, bounds) {
        final layout = DeckLayout(bounds);
        final toolbar = DeckToolbar(
          search: TextField(
            key: const Key('deck-square-search'),
            controller: _search,
            style: DeckCenterTheme.textStyle(14),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: '搜索卡组名 / 贡献者',
              prefixIcon: Icon(Icons.search, size: 21),
            ),
            onSubmitted: (value) => controller.refresh(keyword: value.trim()),
          ),
          action: IconButton(
            tooltip: '刷新',
            onPressed: controller.refresh,
            icon: const Icon(
              Icons.refresh_rounded,
              color: DeckCenterTheme.muted,
            ),
          ),
          filters: Row(
            children: [
              for (final sort in SquareSort.values)
                DeckFilter(
                  key: Key('deck-square-sort-${sort.name}'),
                  label: switch (sort) {
                    SquareSort.latest => '最新',
                    SquareSort.like => '点赞',
                    SquareSort.rank => '天梯',
                  },
                  selected: state.sort == sort,
                  onPressed: () => controller.refresh(sort: sort),
                ),
              const SizedBox(width: 10),
              Text(
                '共 ${_compactCount(state.total)} 副',
                style: DeckCenterTheme.textStyle(
                  12,
                  color: DeckCenterTheme.muted,
                ),
              ),
            ],
          ),
        );
        return Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: bounds.maxHeight * .7),
              child: SingleChildScrollView(
                primary: false,
                padding: EdgeInsets.symmetric(
                  horizontal: layout.inset,
                  vertical: layout.short ? 8 : 16,
                ),
                child: toolbar,
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: controller.refresh,
                child: _DeckList(state: state, layout: layout),
              ),
            ),
          ],
        );
      },
    );
  }
}

String _compactCount(int value) {
  if (value >= 1000) {
    final compact = (value / 1000).toStringAsFixed(value % 1000 == 0 ? 0 : 1);
    return '${compact}k';
  }
  return '$value';
}

class _DeckList extends ConsumerWidget {
  const _DeckList({required this.state, required this.layout});
  final DeckLayout layout;
  final SquareState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.error != null && state.decks.isEmpty) {
      console.log('Error: ${state.error}');
      return _ScrollableMessage(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              state.error!,
              style: DeckCenterTheme.textStyle(14, color: DeckCenterTheme.body),
            ),
            TextButton(
              onPressed: () =>
                  ref.read(squareControllerProvider.notifier).refresh(),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (state.decks.isEmpty && state.loading) {
      return const Center(
        child: CircularProgressIndicator(color: DeckCenterTheme.cyan),
      );
    }
    if (state.decks.isEmpty) {
      return _ScrollableMessage(
        child: Text(
          '暂无卡组',
          style: DeckCenterTheme.textStyle(14, color: DeckCenterTheme.muted),
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.pixels >=
            notification.metrics.maxScrollExtent - 80) {
          ref.read(squareControllerProvider.notifier).loadMore();
        }
        return false;
      },
      child: GridView.builder(
        primary: false,
        key: const Key('deck-square-grid'),
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          layout.inset,
          0,
          layout.inset,
          layout.inset,
        ),
        gridDelegate: layout.grid(context),
        itemCount: state.decks.length + (state.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= state.decks.length) {
            return const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: DeckCenterTheme.cyan,
              ),
            );
          }
          final deck = state.decks[index];
          return _DeckSquareTile(
            deck: deck,
            fallbackCode: state.coverFallbacks[deck.deckId],
            enableCoverFallback: state.enableCoverFallback,
          );
        },
      ),
    );
  }
}

class _ScrollableMessage extends StatelessWidget {
  const _ScrollableMessage({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Center(child: child),
      ),
    ),
  );
}

class _DeckSquareTile extends ConsumerStatefulWidget {
  const _DeckSquareTile({
    required this.deck,
    this.fallbackCode,
    this.enableCoverFallback = false,
  });
  final DeckSummary deck;
  final int? fallbackCode;
  final bool enableCoverFallback;

  @override
  ConsumerState<_DeckSquareTile> createState() => _DeckSquareTileState();
}

class _DeckSquareTileState extends ConsumerState<_DeckSquareTile> {
  bool _hasOwnCover(DeckSummary deck) =>
      deck.coverCodes.isNotEmpty || deck.coverCode != null;

  @override
  void initState() {
    super.initState();
    _requestFallbackCover();
  }

  @override
  void didUpdateWidget(covariant _DeckSquareTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deck.deckId != widget.deck.deckId ||
        oldWidget.fallbackCode != widget.fallbackCode) {
      _requestFallbackCover();
    }
  }

  void _requestFallbackCover() {
    final deck = widget.deck;
    if (!widget.enableCoverFallback ||
        _hasOwnCover(deck) ||
        widget.fallbackCode != null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(squareControllerProvider.notifier)
          .ensureCoverFallback(deck.deckId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final deck = widget.deck;
    final codes = deck.coverCodes.isNotEmpty
        ? deck.coverCodes.take(4).toList()
        : [if (deck.coverCode != null) deck.coverCode!];
    final fallback = widget.fallbackCode;
    if (codes.isEmpty && fallback != null && fallback > 0) codes.add(fallback);
    return DeckTile(
      key: Key('deck-square-card-${deck.deckId}'),
      name: deck.name,
      codes: codes,
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ProviderScope(child: DeckDetailDialog(deckId: deck.deckId)),
          ),
        );
      },
      badge: deck.rank > 0
          ? Text(
              '天梯 #${deck.rank}',
              style: DeckCenterTheme.textStyle(11, color: DeckCenterTheme.gold),
            )
          : null,
      subtitle: Row(
        children: [
          Expanded(
            child: Text(deck.contributor.isEmpty ? '匿名' : deck.contributor),
          ),
          const SizedBox(width: 6),
          const Icon(
            Icons.favorite_rounded,
            size: 14,
            color: DeckCenterTheme.danger,
          ),
          const SizedBox(width: 4),
          Text(_compactCount(deck.likeCount)),
        ],
      ),
    );
  }
}
