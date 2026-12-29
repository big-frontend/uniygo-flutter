import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'cards.dart';
import 'kit.dart';
import 'scenario.dart';

class PileTray extends StatefulWidget {
  const PileTray({
    super.key,
    required this.field,
    required this.pile,
    required this.onHover,
    required this.onSelect,
    required this.close,
  });
  final RiderField field;
  final Pile pile;
  final ValueChanged<CardInfo?> onHover;
  final ValueChanged<CardInfo> onSelect;
  final VoidCallback close;
  @override
  State<PileTray> createState() => _PileTrayState();
}

class _PileTrayState extends State<PileTray> {
  final _scroll = ScrollController();
  int? _selected;
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _move(double dx) {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(
      (_scroll.offset + dx).clamp(0.0, _scroll.position.maxScrollExtent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rival = widget.field.rival;
    final color = rival ? amber : ice;
    final pile = widget.pile;
    final title =
        '${rival ? "对方" : "我方"}${pile == Pile.extra ? "额外卡组" : pile.title}';
    final cards = widget.field.cards(pile);
    final hidden = pile == Pile.extra && rival && cards.nonNulls.isEmpty;
    const pitch = 137.0;
    return Plate(
      cut: 16,
      edge: color,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 28, right: 12),
            child: Row(
              children: [
                Text(title, style: type(21, color: color)),
                const SizedBox(width: 14),
                Text('${cards.length}', style: number(23)),
                const Spacer(),
                if (cards.isNotEmpty && !hidden)
                  Text(
                    pile == Pile.grave ? '最新入墓优先' : '悬停查看详情',
                    style: type(16, color: silver),
                  ),
                const SizedBox(width: 15),
                IconButton(
                  icon: const Icon(Icons.close, color: white),
                  tooltip: '返回手牌',
                  onPressed: widget.close,
                ),
              ],
            ),
          ),
          Expanded(
            child: cards.isEmpty || hidden
                ? Center(
                    child: Text(
                      hidden ? '对方额外卡组未公开' : '暂无卡片',
                      style: type(21, color: silver),
                    ),
                  )
                : Row(
                    children: [
                      IconButton(
                        onPressed: () => _move(-pitch * 8),
                        icon: const Icon(
                          Icons.chevron_left_rounded,
                          size: 32,
                          color: ice,
                        ),
                      ),
                      Expanded(
                        child: Listener(
                          onPointerSignal: (e) {
                            if (e is PointerScrollEvent &&
                                e.scrollDelta.dy.abs() >
                                    e.scrollDelta.dx.abs()) {
                              GestureBinding.instance.pointerSignalResolver
                                  .register(e, (_) => _move(e.scrollDelta.dy));
                            }
                          },
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            controller: _scroll,
                            itemExtent: pitch,
                            itemCount: cards.length,
                            itemBuilder: (context, i) {
                              final n = cards.length - i;
                              final card = cards[n - 1];
                              final info = (
                                card: card,
                                origin: '$title  /  #$n',
                                bonus: 0,
                              );
                              void select() {
                                setState(() => _selected = n);
                                widget.onSelect(info);
                              }

                              return MouseRegion(
                                cursor: SystemMouseCursors.click,
                                onEnter: (_) => widget.onHover(info),
                                onExit: (_) => widget.onHover(null),
                                child: GestureDetector(
                                  key: ValueKey(info.origin),
                                  onTap: select,
                                  onSecondaryTap: select,
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 6,
                                    ),
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: n == _selected
                                            ? color
                                            : Colors.white30,
                                        width: 2,
                                      ),
                                      color: ink,
                                    ),
                                    child: Column(
                                      children: [
                                        Expanded(
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              if (card != null)
                                                ArtTile(card.art)
                                              else
                                                CardBack(color, locked: true),
                                              Positioned(
                                                left: 0,
                                                top: 0,
                                                child: ColoredBox(
                                                  color: midnight,
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(4),
                                                    child: Text(
                                                      '#$n',
                                                      style: number(15),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          card?.title ?? '里侧除外',
                                          style: type(
                                            17,
                                            color: n == _selected
                                                ? color
                                                : white,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          card == null
                                              ? '不可查看'
                                              : card.level == 0
                                              ? card.type
                                              : '${card.atk} / ${card.def}',
                                          style: type(15, color: silver),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => _move(pitch * 8),
                        icon: const Icon(
                          Icons.chevron_right_rounded,
                          size: 32,
                          color: ice,
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
