import 'dart:math' as math;

import 'package:biz/widgets/card_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:resource_data/deck_info.dart';

import '../deck_theme.dart';
import '../widgets/deck_overview_layout.dart';

/// 卡组卡表：触屏、鼠标拖动、滚轮与滚动条共用同一滚动位置。
class DeckCardGrid extends StatefulWidget {
  const DeckCardGrid({
    super.key,
    required this.cards,
    required this.cardWidth,
    required this.gap,
    required this.padding,
    this.selectedCode,
    required this.onCardTap,
  });
  final List<DeckCard> cards;
  final double cardWidth;
  final double gap;
  final EdgeInsets padding;
  final int? selectedCode;
  final void Function(int code) onCardTap;

  @override
  State<DeckCardGrid> createState() => _DeckCardGridState();
}

class _DeckCardGridState extends State<DeckCardGrid> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_controller.hasClients) return;
    final delta = event.scrollDelta.dx != 0
        ? event.scrollDelta.dx
        : event.scrollDelta.dy;
    final position = _controller.position;
    if (delta == 0 ||
        (delta < 0 && position.extentBefore == 0) ||
        (delta > 0 && position.extentAfter == 0)) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!_controller.hasClients) return;
      final position = _controller.position;
      _controller.jumpTo(
        (position.pixels + delta).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context).copyWith(
      dragDevices: {
        ...ScrollConfiguration.of(context).dragDevices,
        PointerDeviceKind.mouse,
      },
      scrollbars: false,
    ),
    child: Listener(
      onPointerSignal: _onPointerSignal,
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: widget.cards.isNotEmpty,
        interactive: true,
        thickness: 3,
        radius: const Radius.circular(2),
        scrollbarOrientation: ScrollbarOrientation.bottom,
        child: Padding(
          padding: widget.padding,
          child: LayoutBuilder(
            builder: (context, bounds) {
              final gap = widget.gap;
              final width = widget.cardWidth;
              final height = width * DeckOverviewLayout.ratio;
              // 按实际高度容纳完整行。无法同屏时横向滚动，不压缩卡图比例。
              final maxRows = math.max(
                1,
                ((bounds.maxHeight + gap + 1e-6) / (height + gap)).floor(),
              );
              if (widget.cards.isEmpty) {
                return Center(
                  child: Text(
                    '（空）',
                    style: DeckCenterTheme.textStyle(
                      12,
                      color: DeckCenterTheme.faint,
                    ),
                  ),
                );
              }
              // 与编辑器一样从左到右排卡。横向网格按列构建，末行不足时补空格。
              final count = widget.cards.length;
              final capacity = math.max(
                1,
                ((bounds.maxWidth + gap) / (width + gap)).floor(),
              );
              final rows = math.min(
                maxRows,
                (count + capacity - 1) ~/ capacity,
              );
              // 优先填满整行，再将不足一列的余量分给间距。少量卡片仍靠左排列。
              final columns = math.max(
                math.min(capacity, count),
                (count + rows - 1) ~/ rows,
              );
              final columnGap = columns == capacity && columns > 1
                  ? ((bounds.maxWidth - columns * width) / (columns - 1)).clamp(
                      gap,
                      gap * 2.5,
                    )
                  : gap;
              return Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  height: rows * (height + gap) - gap,
                  child: GridView.builder(
                    controller: _controller,
                    scrollDirection: Axis.horizontal,
                    physics: const ClampingScrollPhysics(),
                    padding: EdgeInsets.zero,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: rows,
                      mainAxisExtent: width,
                      mainAxisSpacing: columnGap,
                      crossAxisSpacing: gap,
                    ),
                    itemCount: rows * columns,
                    itemBuilder: (context, index) {
                      final position = (index % rows) * columns + index ~/ rows;
                      if (position >= count) return const SizedBox.shrink();
                      final card = widget.cards[position];
                      return _DetailCard(
                        card: card,
                        width: width,
                        selected: widget.selectedCode == card.code,
                        onTap: widget.onCardTap,
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({
    required this.card,
    required this.width,
    required this.selected,
    required this.onTap,
  });
  final bool selected;
  final double width;
  final DeckCard card;
  final void Function(int code) onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: Key('deck-detail-card-${card.code}'),
    onTap: () => onTap(card.code),
    child: Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(1),
          child: CardImage(
            code: card.code,
            width: width,
            height: width * DeckOverviewLayout.ratio,
          ),
        ),
        if (selected)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: DeckCenterTheme.cyan, width: 2),
              ),
            ),
          ),
        if (card.count > 1)
          Positioned(
            right: 2,
            bottom: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
              color: DeckCenterTheme.background.withValues(alpha: .86),
              child: Text(
                '×${card.count}',
                style: DeckCenterTheme.textStyle(
                  11,
                  color: DeckCenterTheme.cyan,
                  weight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
