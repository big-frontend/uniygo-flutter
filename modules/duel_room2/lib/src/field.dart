import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'cards.dart';
import 'kit.dart';
import 'scenario.dart';

/// The two rows share the same column pitch regardless of hand or pile size.
class Formation extends StatelessWidget {
  static const pitch = 124.0;
  static const width = pitch * 5;
  static const top = 119.0, bottom = 257.0;
  static const monsterHeight = 96.0, backHeight = 47.0, spacing = 8.0;
  static const centerOffset = monsterHeight / 2 + spacing + backHeight;
  static double centerX(double w, int i) => w / 2 + (i - 2) * pitch;

  const Formation({
    super.key,
    required this.game,
    required this.rival,
    required this.onHover,
    required this.selected,
    required this.onPick,
    required this.onInspect,
    required this.selectedSet,
  });
  final RidingScenario game;
  final bool rival;
  final int? selected, selectedSet;
  final ValueChanged<CardInfo?> onHover;
  final ValueChanged<CardInfo> onInspect;
  final void Function(int column, bool back, CardInfo info) onPick;

  @override
  Widget build(BuildContext context) {
    final side = game.side(rival);
    final accent = rival ? amber : ice;
    Widget slot(int i, bool back) {
      final occupied = back ? side.sets.contains(i) : side.monsters[i] != null;
      final card = back ? (rival ? null : RideCard.boost) : side.monsters[i];
      final info = (
        card: card,
        origin: '${rival ? "对方" : "我方"}${back ? "盖卡" : "怪兽"}  /  第 ${i + 1} 列',
        bonus: back || rival ? 0 : game.bonus,
      );
      final defending = side.guards.contains(i);
      final selectedNow =
          occupied && (back ? (!rival && selectedSet == i) : selected == i);
      final active = game.phase == RidePhase.battle && !back && game.full;
      final color = selectedNow && rival ? const Color(0xffffd15c) : accent;
      final dim = active && !rival && !game.canStrike(i);
      void choose() => onPick(i, back, info);
      final box = Container(
        width: pitch - 12,
        height: back ? backHeight : monsterHeight,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: occupied ? const Color(0xf5081428) : const Color(0x80112338),
          border: Border.all(
            color: color.withValues(
              alpha: selectedNow
                  ? 1
                  : occupied
                  ? .69
                  : .4,
            ),
            width: selectedNow ? 3 : 1.4,
          ),
          borderRadius: BorderRadius.circular(6),
          boxShadow: selectedNow
              ? [BoxShadow(color: color.withValues(alpha: .7), blurRadius: 16)]
              : [const BoxShadow(color: Colors.black45, blurRadius: 8)],
        ),
        child: !occupied
            ? Center(
                child: Icon(
                  back ? Icons.auto_awesome_outlined : Icons.shield_outlined,
                  color: accent.withValues(alpha: .46),
                  size: 22,
                ),
              )
            : back
            ? Stack(
                fit: StackFit.expand,
                children: [
                  CardBack(accent),
                  if (i == 0 || i == 4)
                    Positioned(
                      left: i == 0 ? 6 : null,
                      right: i == 4 ? 6 : null,
                      top: 5,
                      child: Text(
                        'P',
                        style: number(14, (i == 0) != rival ? ice : amber),
                      ),
                    ),
                ],
              )
            : Column(
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ArtTile(card!.art),
                        Positioned(
                          left: 0,
                          top: 0,
                          child: ColoredBox(
                            color: midnight,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    color: Color(0xffffcf69),
                                    size: 15,
                                  ),
                                  Text('${card.level}', style: number(15)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (active && selectedNow && rival)
                          const Center(
                            child: Icon(
                              Icons.gps_fixed_rounded,
                              color: white,
                              size: 34,
                              shadows: [Shadow(blurRadius: 6)],
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 26,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            defending
                                ? Icons.shield_outlined
                                : Icons.arrow_outward_rounded,
                            size: 19,
                            color: color,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${defending ? card.def : card.atk + info.bonus}',
                            style: number(21, selectedNow ? color : white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      );
      if (!occupied) return box;
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => onHover(info),
        onExit: (_) => onHover(null),
        child: GestureDetector(
          key: ValueKey(info.origin),
          onTap: choose,
          onSecondaryTap: () => onInspect(info),
          child: Opacity(opacity: dim ? .63 : 1, child: box),
        ),
      );
    }

    Widget line(bool back) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [for (int i = 0; i < 5; i++) slot(i, back)],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        line(rival),
        const SizedBox(height: spacing),
        line(!rival),
      ],
    );
  }
}

class RideSidebar extends StatelessWidget {
  const RideSidebar({
    super.key,
    required this.game,
    required this.open,
    required this.onPile,
  });
  final RidingScenario game;
  final StackId? open;
  final ValueChanged<StackId> onPile;
  @override
  Widget build(BuildContext context) {
    Widget group(bool rival) {
      final color = rival ? amber : ice;
      return Plate(
        edge: color.withValues(alpha: .65),
        cut: 14,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(Icons.style_outlined, color: color, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    rival ? '对方区域' : '我方区域',
                    style: type(18, color: color, tracking: 1.3),
                  ),
                  const Spacer(),
                  Text('场地  —', style: type(15, color: silver)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final p in Pile.values)
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final id = (rival: rival, pile: p);
                          final active = open == id;
                          return Material(
                            color: active
                                ? color.withValues(alpha: .2)
                                : Colors.transparent,
                            child: InkWell(
                              key: ValueKey(id),
                              onTap: () => onPile(id),
                              hoverColor: color.withValues(alpha: .13),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      '${game.side(rival).cards(p).length}',
                                      style: number(27, active ? color : white),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      p.title,
                                      style: type(
                                        17,
                                        color: active ? color : silver,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final log = game.log;
    return Column(
      children: [
        group(true),
        const SizedBox(height: 16),
        Expanded(
          child: Plate(
            color: const Color(0xd4051125),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.receipt_long_outlined,
                        color: silver,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Text('决斗记录', style: type(19, tracking: 1.4)),
                    ],
                  ),
                  const Divider(color: Colors.white24, height: 26),
                  Expanded(
                    child: ListView.builder(
                      padding: EdgeInsets.zero,

                      itemCount: log.length,
                      itemBuilder: (_, i) {
                        final n = log.length - i;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                n.toString().padLeft(2, '0'),
                                style: number(
                                  17,
                                  i == 0 ? ice : silver,
                                ).copyWith(height: 1.55),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Text(
                                  log[n - 1],
                                  style: type(
                                    17,
                                    color: i == 0 ? white : silver,
                                    height: 1.5,
                                    weight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        group(false),
      ],
    );
  }
}

/// A short, non-interactive trace uses the very same columns as hit testing.
class StrikePulse extends CustomPainter {
  const StrikePulse(this.from, this.to, this.t);
  final int from, to;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final a = Offset(
      Formation.centerX(size.width, from),
      size.height - Formation.bottom - Formation.centerOffset,
    );
    final b = Offset(
      Formation.centerX(size.width, to),
      Formation.top + Formation.centerOffset,
    );
    final head = Offset.lerp(a, b, (t / .48).clamp(0.0, 1.0))!;
    final tail = Offset.lerp(a, b, ((t - .18) / .54).clamp(0.0, 1.0))!;
    final glow = Paint()
      ..color = ice
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9)
      ..strokeWidth = 13;
    canvas.drawLine(tail, head, glow);
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..color = white
        ..strokeWidth = 4,
    );
    if (t < .48) return;
    final u = (t - .48) / .52;
    final sparks = Paint()
      ..strokeCap = StrokeCap.round
      ..color = amber.withValues(alpha: 1 - u)
      ..strokeWidth = 3;
    for (int i = 0; i < 20; i++) {
      final direction = Offset.fromDirection(i * math.pi / 10);
      final end = b + direction * ((i.isEven ? 145 : 95) * math.sqrt(u));
      canvas.drawLine(end - direction * (1 - u) * 37, end, sparks);
    }
    canvas.drawCircle(b, 15 + u * 76, sparks..style = PaintingStyle.stroke);
    canvas.drawCircle(b, (1 - u) * 37, glow..color = white);
  }

  @override
  bool shouldRepaint(StrikePulse old) =>
      t != old.t || from != old.from || to != old.to;
}
