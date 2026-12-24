import 'dart:math' as math;

import 'package:biz/theme/duel_theme.dart';
import 'package:flutter/widgets.dart';

import '../editor/editor_rules.dart';

/// 按分区内合并后的卡图数排版。下方两区并排时共享高度，卡宽独立计算。
class DeckOverviewLayout {
  const DeckOverviewLayout._({
    required this.split,
    required this.gap,
    required this.inset,
    required this.headerHeight,
    required this.fits,
    required this.extraHeight,
    required this.sideHeight,
    required this.mainWidth,
    required this.extraWidth,
    required this.sideWidth,
  });

  static const ratio = 86 / 59;
  static const _detailMinWidth = 28.0;
  static const _compactInset = 6.0;

  // 只读卡图没有编辑器的加减按钮，横屏可用更小的卡图和标题。
  static double _detailHeader(double scale) => math.max(26, 18 * scale + 8);
  static double minimumDetailHeight(double scale) =>
      3 * (_detailHeader(scale) + _compactInset + _detailMinWidth * ratio);

  final bool split;
  final double gap;
  final double inset;
  final double headerHeight;
  final bool fits;
  final double extraHeight;
  final double sideHeight;
  final double mainWidth;
  final double extraWidth;
  final double sideWidth;

  double cardWidth(DeckZone zone) => switch (zone) {
    DeckZone.main => mainWidth,
    DeckZone.extra => extraWidth,
    DeckZone.side => sideWidth,
  };

  double cardHeight(DeckZone zone) => cardWidth(zone) * ratio;

  static DeckOverviewLayout fit(
    Size size,
    DeckEditState deck,
    double fontScale,
  ) => forCounts(
    size,
    fontScale,
    mainCards: deck.main.length,
    extraCards: deck.extra.length,
    sideCards: deck.side.length,
  );

  static DeckOverviewLayout forCounts(
    Size size,
    double fontScale, {
    required int mainCards,
    required int extraCards,
    required int sideCards,
    bool readOnly = false,
  }) {
    final compact = size.height < 480;
    final gap = compact ? 3.0 : 4.0;
    final inset = compact ? _compactInset : 9.0;
    final headerHeight = compact && readOnly
        ? _detailHeader(fontScale)
        : math.max(compact ? 32.0 : 36.0, 18 * fontScale + 12);
    final overhead = headerHeight + inset - gap;
    final minWidth = compact && readOnly ? _detailMinWidth : 34.0;
    final maxWidth = compact
        ? 68.0
        : (size.width * .14).floorToDouble().clamp(98.0, 148.0);
    final full = size.width - 2 * inset;
    final half = (full - gap) / 2;

    int rows(int count, double space, double width) {
      final columns = math.max(1, ((space + gap) / (width + gap)).floor());
      return math.max(1, (count + columns - 1) ~/ columns);
    }

    double height(int count, double space, double width) {
      if (count == 0) return overhead + minWidth * ratio + gap;
      return overhead + rows(count, space, width) * (width * ratio + gap);
    }

    var bestScore = double.negativeInfinity;
    var split = false;
    var mainWidth = minWidth;
    var lowerWidth = minWidth;
    var extraHeight = 0.0;
    var sideHeight = 0.0;

    final canSplit =
        (!readOnly || size.width >= 600) && half >= 165 * fontScale;
    for (final parallel in [if (canSplit) true, false]) {
      final space = parallel ? half : full;
      // 下方卡宽递增时，留给主卡组的高度只会减少。两个游标各扫描一次。
      var main = maxWidth;
      for (var lower = minWidth; lower <= maxWidth; lower++) {
        final extra = height(extraCards, space, lower);
        final side = height(sideCards, space, lower);
        final bottom = parallel ? math.max(extra, side) : extra + side;
        final available = size.height - bottom;
        while (main > minWidth && height(mainCards, full, main) > available) {
          main--;
        }
        final unused = available - height(mainCards, full, main);
        // 完整同屏优先。用较小的卡宽约束评分，避免靠缩小下方卡片换取过大的主卡。
        // 相近的方案优先选主卡组留白少的，主卡图放大超过 25% 后不再额外加分。
        final score = unused < 0
            ? unused
            : readOnly && mainCards == 0
            ? lower * lower
            : math.min(main, lower) *
                  math.min(main, lower * 1.25) *
                  (1 - unused / size.height);
        if (score > bestScore) {
          bestScore = score;
          split = parallel;
          mainWidth = main;
          lowerWidth = lower;
          extraHeight = parallel ? bottom : extra;
          sideHeight = parallel ? bottom : side;
        }
        if (unused < 0) break;
      }
    }

    final fits = bestScore >= 0;
    final space = split ? half : full;
    if (readOnly && split && mainCards + extraCards + sideCards == 0) {
      // 空卡表仍保留三个分区，主卡组占两行，额外与副卡组占一行。
      extraHeight = sideHeight =
          headerHeight + (size.height - 2 * headerHeight) / 3;
    }
    if (!fits) {
      // 最小卡图仍放不下时，先给每个区域保留一行，再按剩余行数分配滚动视口。
      final lines = [
        rows(mainCards, full, minWidth),
        rows(
          split ? math.max(extraCards, sideCards) : extraCards,
          space,
          minWidth,
        ),
        if (!split) rows(sideCards, space, minWidth),
      ];
      final available = size.height - lines.length * overhead;
      final first = math.min(minWidth * ratio + gap, available / lines.length);
      final rest =
          (available - first * lines.length) /
          math.max(1, lines.reduce((a, b) => a + b) - lines.length);
      extraHeight = overhead + first + (lines[1] - 1) * rest;
      sideHeight = overhead + first + (lines.last - 1) * rest;
    }

    double grow(int count, double available) {
      var width = lowerWidth;
      if (count == 0 || !fits) return width;
      while (width < maxWidth && height(count, space, width + 1) <= available) {
        width++;
      }
      return width;
    }

    return DeckOverviewLayout._(
      split: split,
      gap: gap,
      inset: inset,
      headerHeight: headerHeight,
      fits: fits,
      extraHeight: extraHeight,
      sideHeight: sideHeight,
      mainWidth: mainWidth,
      extraWidth: grow(extraCards, extraHeight),
      sideWidth: grow(sideCards, sideHeight),
    );
  }

  EdgeInsets gridPadding(DeckZone zone) => EdgeInsets.fromLTRB(
    split && zone == DeckZone.side ? gap / 2 : inset,
    inset / 2,
    split && zone == DeckZone.extra ? gap / 2 : inset,
    inset / 2,
  );

  /// 计算列数与渲染使用相同的分区宽度、间距及内边距。
  Widget arrange(Widget Function(DeckZone) section) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(child: section(DeckZone.main)),
      if (split)
        SizedBox(
          height: extraHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: section(DeckZone.extra)),
              Expanded(
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    border: Border(
                      left: BorderSide(color: DuelColors.borderSoft),
                    ),
                  ),
                  child: section(DeckZone.side),
                ),
              ),
            ],
          ),
        )
      else ...[
        SizedBox(height: extraHeight, child: section(DeckZone.extra)),
        SizedBox(height: sideHeight, child: section(DeckZone.side)),
      ],
    ],
  );
}
