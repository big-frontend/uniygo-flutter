import 'dart:developer' as console;

import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:resource_data/deck_info.dart' show DeckSummary;

import '../deck_theme.dart';
import '../widgets/deck_detail_page.dart';
import 'square_controller.dart';

/// 卡组市场页。44px 共用顶栏由父 DeckHub 提供，本页仅绘制其下方内容。
class DeckSquarePage extends ConsumerWidget {
  const DeckSquarePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(squareControllerProvider);
    final controller = ref.read(squareControllerProvider.notifier);
    return ColoredBox(
      color: DeckCenterTheme.background,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 13, 24, 16),
            child: SizedBox(
              height: 34,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('deck-square-search'),
                      style: DeckCenterTheme.textStyle(9),
                      cursorColor: DeckCenterTheme.cyan,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: '搜索卡组名 / 贡献者',
                        hintStyle: DeckCenterTheme.textStyle(
                          8.5,
                          color: DeckCenterTheme.faint,
                        ),
                        prefixIcon: const Icon(
                          Icons.search,
                          color: DeckCenterTheme.muted,
                          size: 13,
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        contentPadding: const EdgeInsets.only(right: 10),
                        filled: true,
                        fillColor: DeckCenterTheme.panel,
                        enabledBorder: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(2)),
                          borderSide: BorderSide(color: DeckCenterTheme.border),
                        ),
                        focusedBorder: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(2)),
                          borderSide: BorderSide(color: DeckCenterTheme.cyan),
                        ),
                      ),
                      onSubmitted: (value) =>
                          controller.refresh(keyword: value.trim()),
                    ),
                  ),
                  const SizedBox(width: 16),
                  for (final sort in SquareSort.values) ...[
                    _SortButton(
                      sort: sort,
                      selected: state.sort == sort,
                      onPressed: () => controller.refresh(sort: sort),
                    ),
                    if (sort != SquareSort.rank) const SizedBox(width: 6),
                  ],
                  const SizedBox(width: 22),
                  SizedBox(
                    width: 244,
                    child: Text(
                      '共 ${_compactCount(state.total)} 副卡组 · 下拉刷新 / 滚动加载更多',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckCenterTheme.textStyle(
                        7.5,
                        color: DeckCenterTheme.faint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: DeckCenterTheme.cyan,
              backgroundColor: DeckCenterTheme.panelAlt,
              onRefresh: controller.refresh,
              child: _DeckList(state: state),
            ),
          ),
        ],
      ),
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

class _SortButton extends StatelessWidget {
  const _SortButton({
    required this.sort,
    required this.selected,
    required this.onPressed,
  });

  final SquareSort sort;
  final bool selected;
  final VoidCallback onPressed;

  String get label => switch (sort) {
    SquareSort.latest => '最新',
    SquareSort.like => '点赞',
    SquareSort.rank => '天梯',
  };

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 64,
    height: 34,
    child: TextButton(
      key: Key('deck-square-sort-${sort.name}'),
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(2),
          side: BorderSide(
            color: selected ? DeckCenterTheme.cyan : DeckCenterTheme.border,
          ),
        ),
        backgroundColor: selected
            ? DeckCenterTheme.panelActive
            : DeckCenterTheme.panel,
        foregroundColor: selected
            ? DeckCenterTheme.cyan
            : DeckCenterTheme.muted,
        textStyle: DeckCenterTheme.textStyle(
          8.5,
          color: selected ? DeckCenterTheme.cyan : DeckCenterTheme.muted,
        ),
      ),
      child: Text(label),
    ),
  );
}

class _DeckList extends ConsumerWidget {
  const _DeckList({required this.state});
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
              style: DeckCenterTheme.textStyle(10, color: DeckCenterTheme.body),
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
          style: DeckCenterTheme.textStyle(10, color: DeckCenterTheme.muted),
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
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final crossAxisCount = width >= 700
              ? 4
              : width >= 510
              ? 3
              : width >= 340
              ? 2
              : 1;
          return GridView.builder(
            key: const Key('deck-square-grid'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              childAspectRatio: 190 / 104,
              mainAxisSpacing: 16,
              crossAxisSpacing: 12,
            ),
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
      child: SizedBox(
        height: constraints.maxHeight,
        width: constraints.maxWidth,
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('deck-square-card-${deck.deckId}'),
        borderRadius: BorderRadius.circular(2),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  ProviderScope(child: DeckDetailDialog(deckId: deck.deckId)),
            ),
          );
        },
        child: Ink(
          decoration: DeckCenterTheme.panelDecoration(),
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              _StackedDeckCover(deck: deck, fallbackCode: widget.fallbackCode),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deck.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckCenterTheme.textStyle(
                        9.5,
                        weight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      deck.contributor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckCenterTheme.textStyle(
                        7.5,
                        color: DeckCenterTheme.muted,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Text(
                          '赞 ${deck.likeCount}',
                          style: DeckCenterTheme.textStyle(
                            7.5,
                            color: DeckCenterTheme.danger,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          deck.rank > 0 ? '天梯 #${deck.rank}' : '最新',
                          style: DeckCenterTheme.textStyle(
                            7.5,
                            color: deck.rank > 0
                                ? DeckCenterTheme.gold
                                : DeckCenterTheme.faint,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      '主 40 · 额 15 · 副 15',
                      style: DeckCenterTheme.textStyle(
                        7,
                        color: DeckCenterTheme.faint,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StackedDeckCover extends StatelessWidget {
  const _StackedDeckCover({required this.deck, this.fallbackCode});
  final DeckSummary deck;
  final int? fallbackCode;

  @override
  Widget build(BuildContext context) {
    final codes = deck.coverCodes.isNotEmpty
        ? deck.coverCodes.take(4).toList()
        : [if (deck.coverCode != null) deck.coverCode!];
    final fallback = fallbackCode;
    if (codes.isEmpty && fallback != null && fallback > 0) {
      codes.add(fallback);
    }
    final count = codes.isEmpty ? 1 : codes.length;
    return SizedBox(
      width: 62,
      height: 70,
      child: Stack(
        children: [
          // 第一张在最前，后续封面依次露出左侧边缘。
          for (var index = count - 1; index >= 0; index--)
            Positioned(
              left: (count - index - 1) * 6.0,
              top: (count - index - 1) * 2.0,
              child: _DeckCover(
                code: codes.isEmpty ? null : codes[index],
                width: 44,
                height: 64,
                shade: const Color(0xFF17364B),
              ),
            ),
        ],
      ),
    );
  }
}

class _DeckCover extends StatelessWidget {
  const _DeckCover({
    this.code,
    required this.width,
    required this.height,
    required this.shade,
  });
  final int? code;
  final double width;
  final double height;
  final Color shade;

  @override
  Widget build(BuildContext context) {
    final cardCode = code;
    return ClipRRect(
      borderRadius: BorderRadius.circular(1),
      child: ColoredBox(
        color: shade,
        child: cardCode == null
            ? SizedBox(
                key: const ValueKey('deck-cover-placeholder'),
                width: width,
                height: height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF1B3A55), Color(0xFF0B1C2E)],
                    ),
                    borderRadius: BorderRadius.circular(1),
                    border: Border.all(
                      color: DeckCenterTheme.border.withValues(alpha: 0.9),
                    ),
                  ),
                  child: Icon(
                    Icons.style_outlined,
                    size: 20,
                    color: DeckCenterTheme.muted.withValues(alpha: 0.75),
                  ),
                ),
              )
            : CardImage(code: cardCode, width: width, height: height),
      ),
    );
  }
}
