import 'package:biz/widgets/card_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:resource_data/deck_info.dart';

import '../deck_theme.dart';

/// 卡组卡表：触屏、鼠标拖动、滚轮与滚动条共用同一滚动位置。
class DeckCardGrid extends StatefulWidget {
  const DeckCardGrid({
    super.key,
    required this.cards,
    required this.rows,
    required this.onCardTap,
  });
  final List<DeckCard> cards;
  final int rows;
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
    if (delta == 0 || _controller.position.maxScrollExtent <= 0) return;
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
        thumbVisibility: true,
        interactive: true,
        thickness: 3,
        radius: const Radius.circular(2),
        scrollbarOrientation: ScrollbarOrientation.bottom,
        child: Stack(
          children: [
            GridView.builder(
              controller: _controller,
              scrollDirection: Axis.horizontal,
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 10),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: widget.rows,
                mainAxisExtent: 44,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemCount: widget.cards.length,
              itemBuilder: (context, index) => _DetailCard(
                card: widget.cards[index],
                onTap: widget.onCardTap,
              ),
            ),
            if (widget.cards.isEmpty)
              Align(
                alignment: Alignment.topLeft,
                child: Text(
                  '（空）',
                  style: DeckCenterTheme.textStyle(
                    8,
                    color: DeckCenterTheme.faint,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.card, required this.onTap});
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
          child: CardImage(code: card.code, width: 44, height: 64),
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
                  7,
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
