import 'dart:math' as math;

import 'package:biz/theme/duel_theme.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';

import '../deck_theme.dart';
import '../widgets/banlist_badge.dart';
import 'editor_rules.dart';

extension ZonePresentation on DeckZone {
  String get label => switch (this) {
    DeckZone.main => '主卡组',
    DeckZone.extra => '额外卡组',
    DeckZone.side => '副卡组',
  };
  int get capacity => this == DeckZone.main ? 60 : 15;
}

/// 卡池卡片提供指定分区的加卡操作，卡组卡片只能拖回卡池。
class _CardDrag {
  const _CardDrag(this.change, this.addTo);
  final VoidCallback change;
  final ValueChanged<DeckZone>? addTo;
}

class EditorDropArea extends StatelessWidget {
  const EditorDropArea({
    super.key,
    required this.child,
    this.pool = false,
    this.zone,
  });
  final Widget child;
  final bool pool;
  final DeckZone? zone;

  @override
  Widget build(BuildContext context) => DragTarget<_CardDrag>(
    onWillAcceptWithDetails: (details) => pool == (details.data.addTo == null),
    onAcceptWithDetails: (details) {
      if (zone == null) {
        details.data.change();
      } else {
        details.data.addTo!(zone!);
      }
    },
    builder: (_, candidates, _) => DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: candidates.isEmpty
            ? null
            : Border.all(
                color: pool ? DeckCenterTheme.danger : DuelColors.accent,
                width: 2,
              ),
      ),
      child: child,
    ),
  );
}

/// 选中区域按自身宽度排卡。复制数量和禁限角标分别在左下、左上。
class EditorCardTile extends StatelessWidget {
  const EditorCardTile({
    super.key,
    required this.code,
    required this.count,
    required this.selected,
    required this.status,
    required this.onInspect,
    required this.onChange,
    this.addTo,
    this.small = false,
    this.name,
  });
  final int code;
  final int count;
  final bool selected;
  final ValueChanged<DeckZone>? addTo;
  bool get remove => addTo == null;
  final bool small;
  final String? name;
  final String? status;
  final VoidCallback onInspect;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return Draggable<_CardDrag>(
      data: _CardDrag(onChange, addTo),
      affinity: Axis.horizontal,
      maxSimultaneousDrags: 1,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Transform.translate(
        offset: const Offset(-30, -76),
        child: Opacity(
          opacity: .9,
          child: SizedBox(
            width: 60,
            height: 87,
            child: CardImage(code: code, width: 60, height: 87),
          ),
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: CardImage(code: code, width: 96, height: 140),
          ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5),
                side: BorderSide(
                  color: selected ? DuelColors.accent : Colors.white12,
                  width: selected ? 2 : 1,
                ),
              ),
              child: Semantics(
                label: '查看${name ?? code}',
                selected: selected,
                child: InkWell(
                  key: Key('inspect-${remove ? 'deck' : 'pool'}-$code'),
                  onTap: onInspect,
                  onDoubleTap: onChange,
                  borderRadius: BorderRadius.circular(5),
                  hoverColor: DuelColors.accent.withValues(alpha: .13),
                ),
              ),
            ),
          ),
          if (status != null)
            Positioned(
              top: 2,
              left: 2,
              child: BanlistCornerBadge(status: status!),
            ),
          if (count > (remove ? 1 : 0))
            Positioned(
              left: 2,
              bottom: 3,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xEB050B13),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: small ? 1 : 3,
                    vertical: 2,
                  ),
                  child: Text(
                    small ? '$count' : '×$count',
                    style: DeckCenterTheme.textStyle(
                      11,
                      weight: FontWeight.bold,
                      color: DuelColors.accent,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class DeckBoard extends StatelessWidget {
  const DeckBoard({
    super.key,
    required this.zone,
    required this.deck,
    required this.cardBuilder,
  });
  final DeckZone zone;
  final DeckEditState deck;
  final IndexedWidgetBuilder cardBuilder;

  @override
  Widget build(BuildContext context) {
    final cards = deck.zoneOf(zone);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          colors: [Color(0xFF10283C), DuelColors.panel],
          radius: .86,
        ),
      ),
      child: CustomPaint(
        painter: const _MatPainter(),
        child: LayoutBuilder(
          builder: (context, bounds) {
            if (cards.isEmpty) return EmptyDeckZone(zone: zone);
            final short = bounds.maxHeight < 320;
            final gap = short ? 5.0 : 8.0;
            final columns = math.max(
              3,
              ((bounds.maxWidth - gap * 3) / (short ? 68 : 78)).floor(),
            );
            return GridView.builder(
              key: PageStorageKey('deck-board-${zone.name}'),
              primary: false,
              padding: EdgeInsets.all(gap * 2),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                childAspectRatio: 59 / 86,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
              ),
              itemCount: cards.length,
              itemBuilder: cardBuilder,
            );
          },
        ),
      ),
    );
  }
}

class EmptyDeckZone extends StatelessWidget {
  const EmptyDeckZone({super.key, required this.zone});
  final DeckZone zone;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      if (bounds.maxHeight < 88) {
        return Center(
          child: Text(
            '${zone.label}为空',
            style: DeckCenterTheme.textStyle(13, color: DuelColors.textMuted),
          ),
        );
      }

      final hint = switch (zone) {
        DeckZone.main => '双击或拖入加卡，双击或拖回卡池移除',
        DeckZone.extra => '可加入融合、同调、超量和连接怪兽',
        DeckZone.side => '双击卡池卡片或拖入此处加入副卡组',
      };
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (bounds.maxHeight > 135) ...[
                Flexible(
                  child: SizedBox(
                    width: 230,
                    height: bounds.maxHeight > 300 ? 140 : 112,
                    child: const CustomPaint(painter: _EmptyDeckPainter()),
                  ),
                ),
                SizedBox(height: bounds.maxHeight > 300 ? 20 : 8),
              ],
              Text(
                '${zone.label}为空',
                style: DeckCenterTheme.textStyle(
                  bounds.maxHeight > 300 ? 18 : 15,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                hint,
                style: DeckCenterTheme.textStyle(
                  13,
                  color: DuelColors.textMuted,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _MatPainter extends CustomPainter {
  const _MatPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x365C8BA4);
    for (double x = size.width / 2 % 20; x < size.width; x += 20) {
      for (double y = size.height / 2 % 20; y < size.height; y += 20) {
        canvas.drawCircle(Offset(x, y), .75, paint);
      }
    }
    paint
      ..color = DuelColors.borderPanel
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final x in [1, -1]) {
      for (final y in [1, -1]) {
        canvas.save();
        canvas.translate(
          x > 0 ? 6 : size.width - 6,
          y > 0 ? 6 : size.height - 6,
        );
        canvas.scale(x.toDouble(), y.toDouble());
        canvas.drawPath(
          Path()
            ..moveTo(0, 10)
            ..lineTo(0, 0)
            ..lineTo(10, 0),
          paint,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_MatPainter oldDelegate) => false;
}

/// 纯矢量的三张卡背，仅缩放插画，不缩放控件或文字。
class _EmptyDeckPainter extends CustomPainter {
  const _EmptyDeckPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(math.min(1.15, math.min(size.width / 180, size.height / 118)));
    for (final side in [-1, 1, 0]) {
      canvas.save();
      final front = side == 0;
      canvas.translate(side * 36, front ? -3 : 7);
      canvas.rotate(.33 * side);
      final rect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-31, -45, 62, 90),
        const Radius.circular(5),
      );
      final paint = Paint()
        ..color = front ? DuelColors.accent : DuelColors.accentDim;
      canvas.drawShadow(Path()..addRRect(rect), Colors.black, 7, false);
      canvas.drawRRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: front
                ? const [Color(0xFF164563), Color(0xFF081728)]
                : const [Color(0xFF122F45), DuelColors.panel],
          ).createShader(rect.outerRect),
      );
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3;
      canvas.drawRRect(rect, paint);
      paint
        ..strokeWidth = .8
        ..color = paint.color.withValues(alpha: .42);
      canvas.drawRRect(rect.deflate(4), paint);
      canvas.drawCircle(Offset.zero, 20, paint);
      final diamond = Path()
        ..moveTo(0, -34)
        ..lineTo(24, 0)
        ..lineTo(0, 34)
        ..lineTo(-24, 0)
        ..close();
      canvas.drawPath(diamond, paint);
      paint
        ..style = PaintingStyle.fill
        ..color = front ? DuelColors.gold : DuelColors.accentDim;
      final star = Path()
        ..moveTo(0, -17)
        ..lineTo(4, -4)
        ..lineTo(13, 0)
        ..lineTo(4, 4)
        ..lineTo(0, 17)
        ..lineTo(-4, 4)
        ..lineTo(-13, 0)
        ..lineTo(-4, -4)
        ..close();
      canvas.drawPath(star, paint);
      canvas.drawCircle(const Offset(-21, -35), 1.6, paint);
      canvas.drawCircle(const Offset(21, 35), 1.6, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_EmptyDeckPainter oldDelegate) => false;
}
