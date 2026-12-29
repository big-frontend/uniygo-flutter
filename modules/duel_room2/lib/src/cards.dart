import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'kit.dart';
import 'scenario.dart';

/// A dedicated cutout is optional. The preview atlas also contains the
/// regular illustration for each card, including the extra-deck monster.
class SummonArt extends StatelessWidget {
  const SummonArt(this.card, {super.key});
  final RideCard card;

  @override
  Widget build(BuildContext context) {
    final name = card.summonArt;
    final fallback = FittedBox(
      child: DecoratedBox(
        decoration: const BoxDecoration(
          boxShadow: [BoxShadow(color: ice, blurRadius: 16)],
        ),
        child: SizedBox(
          width: 148,
          height: 206,
          child: _HandCard(card, selected: false),
        ),
      ),
    );
    if (name == null) return fallback;
    return Image.asset(
      'assets/$name.webp',
      package: 'duel_room2',
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

typedef CardInfo = ({RideCard? card, String origin, int bonus});

class Inspector extends StatelessWidget {
  const Inspector(this.info, {super.key});
  final CardInfo info;
  @override
  Widget build(BuildContext context) {
    final card = info.card;
    final accent = info.origin.startsWith('对方') ? amber : ice;
    return Plate(
      cut: 18,
      edge: accent.withValues(alpha: .7),
      color: const Color(0xed061427),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.layers_outlined, size: 19, color: accent),
                const SizedBox(width: 9),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      info.origin,
                      style: type(17, color: accent, tracking: 1),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: card == null
                    ? CardBack(accent, locked: true)
                    : ArtTile(card.art),
              ),
            ),
            const SizedBox(height: 16),
            if (card == null) ...[
              Text('未公开卡片', style: type(25)),
              const SizedBox(height: 12),
              Text('仅显示卡背', style: type(18, color: silver)),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      card.title,
                      style: type(27, weight: FontWeight.w900),
                    ),
                  ),
                  if (card.level > 0) ...[
                    const Icon(
                      Icons.star_rounded,
                      size: 25,
                      color: Color(0xffffd477),
                    ),
                    Text('${card.level}', style: number(24)),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Text(card.type, style: type(18, color: accent, tracking: 1.1)),
              const SizedBox(height: 16),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    if (card.level == 0) ...[
                      Text('消耗   ', style: type(18, color: silver)),
                      Text('4 SPC', style: number(24)),
                    ] else ...[
                      Text('ATK  ', style: number(16, silver)),
                      Text(
                        '${card.atk + info.bonus}',
                        style: number(25, info.bonus > 0 ? ice : white),
                      ),
                      const SizedBox(width: 24),
                      Text('DEF  ', style: number(16, silver)),
                      Text('${card.def}', style: number(25)),
                    ],
                  ],
                ),
              ),
              const Divider(height: 32, color: Color(0x664cc4e7)),
              Expanded(
                child: SingleChildScrollView(
                  child: Text(
                    '${info.bonus > 0 ? "原始攻击力 ${card.atk}  +${info.bonus}\n" : ""}${card.effect}',
                    style: type(
                      19,
                      height: 1.52,
                      color: const Color(0xffdfebfa),
                      weight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class CardBack extends StatelessWidget {
  const CardBack(this.accent, {super.key, this.locked = false});
  final Color accent;
  final bool locked;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          ink,
          Color.alphaBlend(accent.withValues(alpha: .26), ink),
          ink,
        ],
      ),
    ),
    child: ClipRect(
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (final edge in [16.0, 26.0, 36.0, 46.0, 56.0, 66.0, 76.0])
            OverflowBox(
              maxWidth: 100,
              maxHeight: 100,
              child: Transform.rotate(
                angle: math.pi / 4,
                child: Container(
                  width: edge,
                  height: edge,
                  decoration: BoxDecoration(
                    border: Border.all(color: accent.withValues(alpha: .38)),
                  ),
                ),
              ),
            ),
          Icon(
            locked ? Icons.lock : Icons.diamond_rounded,
            color: accent,
            size: locked ? 24 : 18,
          ),
        ],
      ),
    ),
  );
}

class RideHand extends StatelessWidget {
  const RideHand({
    super.key,
    required this.hand,
    required this.selection,
    required this.onSelect,
    required this.onInspect,
    required this.onHover,
  });
  final List<RideCard> hand;
  final RideCard? selection;
  final ValueChanged<RideCard?> onHover;
  final ValueChanged<RideCard> onSelect, onInspect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = math.min(
        (constraints.maxWidth - 36) / 5,
        constraints.maxHeight / 1.8,
      );
      final middle = (hand.length - 1) / 2;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, card) in hand.indexed)
            AnimatedPositioned(
              key: ValueKey(card),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: width,
              height: width * 1.39,
              left:
                  (constraints.maxWidth - width) / 2 +
                  (i - middle) * (width + 7),
              bottom: selection == card ? 37 : 10 - math.pow(i - middle, 2) * 2,
              child: Transform.rotate(
                angle: selection == card ? 0 : (i - middle) * .039,
                child: Semantics(
                  button: true,
                  selected: card == selection,
                  label: card.title,
                  excludeSemantics: true,
                  onTap: () => onSelect(card),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) => onHover(card),
                    onExit: (_) => onHover(null),
                    child: GestureDetector(
                      onTap: () => onSelect(card),
                      onSecondaryTap: () => onInspect(card),
                      child: _HandCard(card, selected: card == selection),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _HandCard extends StatelessWidget {
  const _HandCard(this.card, {required this.selected});
  final RideCard card;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final spell = card == RideCard.boost;
    final trim = spell ? const Color(0xff67fce1) : const Color(0xffffca89);
    final base = spell ? const Color(0xff087061) : const Color(0xff994923);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          const BoxShadow(
            color: Color(0xd9000000),
            blurRadius: 15,
            offset: Offset(0, 6),
          ),
          if (selected)
            const BoxShadow(color: ice, spreadRadius: 2.5, blurRadius: 16),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  width: selected ? 3 : 1.5,
                  color: selected ? white : trim,
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [trim, base, ink, base, trim],
                  stops: const [0, .25, .62, .88, 1],
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: ink),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      base,
                      const Color(0xff161b2b),
                      const Color(0xff090f20),
                    ],
                  ),
                ),
                child: Column(
                  children: [
                    Expanded(
                      flex: 22,
                      child: Center(
                        child: Text(
                          card.title,
                          style: type(
                            17,
                            tracking: .8,
                            weight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 84,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ArtTile(card.art),
                          Positioned(
                            top: 0,
                            left: 0,
                            child: ColoredBox(
                              color: const Color(0xe1071022),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(3, 1, 5, 3),
                                child: Row(
                                  children: [
                                    Icon(
                                      spell ? Icons.bolt : Icons.star_rounded,
                                      size: 18,
                                      color: trim,
                                    ),
                                    Text(
                                      spell ? 'SP' : '${card.level}',
                                      style: number(15),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 21,
                      child: Center(
                        child: Text(
                          spell ? '高速魔法' : 'ATK  ${card.atk}',
                          style: spell ? type(14, color: trim) : number(16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (selected)
            const Positioned(
              top: -30,
              left: 0,
              right: 0,
              child: Icon(
                Icons.keyboard_arrow_down,
                color: ice,
                size: 30,
                shadows: [Shadow(color: ink, blurRadius: 9)],
              ),
            ),
        ],
      ),
    );
  }
}
