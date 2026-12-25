import 'dart:math' as math;
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:flutter/material.dart';
import 'package:resource_data/card_info.dart';
import '../../field/widgets/card/card_widget.dart';
import '../../theme/duel_theme.dart';
import '../../widgets/arena.dart';

/// 每个分区独立滚动，张数和目标始终留在视口中。
class SidingCardGrid extends StatelessWidget {
  const SidingCardGrid({
    super.key,
    required this.zone,
    required this.cards,
    required this.target,
    required this.onMove,
  });
  final SidingZone zone;
  final List<CardInfo> cards;
  final int target;
  final void Function(SidingZone from, SidingZone to, int index)? onMove;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact = box.maxWidth < 290 || box.maxHeight < 215;
      final pad = compact ? 6.0 : 12.0;
      final (title, icon, color) = switch (zone) {
        SidingZone.main => ('主卡组', Icons.style_rounded, DuelTheme.aqua),
        SidingZone.extra => (
          '额外卡组',
          Icons.auto_awesome,
          const Color(0xffc5adff),
        ),
        SidingZone.side => ('副卡组', Icons.inventory_2_outlined, DuelTheme.gold),
      };
      return ArenaPanel(
        padding: EdgeInsets.all(pad),
        color: color.withValues(alpha: .32),
        child: Column(
          children: [
            Row(
              children: [
                if (box.maxWidth >= 170) ...[
                  Icon(icon, color: color, size: compact ? 16 : 19),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  flex: 5,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 13 : 16,
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${cards.length} / $target',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: compact ? 12 : 15,
                    color: cards.length == target
                        ? DuelTheme.textBody
                        : DuelTheme.warning,
                  ),
                ),
                const SizedBox(width: 6),
                if (box.maxWidth > 220)
                  const Expanded(child: Divider(color: DuelTheme.panelBorder)),
              ],
            ),
            SizedBox(height: pad),
            Expanded(
              child: cards.isEmpty
                  ? Center(
                      child: Icon(icon, color: DuelTheme.panelBorder, size: 32),
                    )
                  : LayoutBuilder(
                      builder: (context, area) {
                        final gap = compact ? 5.0 : 8.0;
                        // 选择可以装下基准卡组的最大卡图，换牌操作不改变列数。
                        final maxCols = math.max(
                          1,
                          ((area.maxWidth + gap) / (48 + gap)).floor(),
                        );
                        final cap = compact ? 72.0 : 108.0;
                        final first = ((area.maxWidth + gap) / (cap + gap))
                            .ceil()
                            .clamp(1, maxCols);
                        var cols = first;
                        double widthFor(int n) =>
                            (area.maxWidth + gap) / n - gap;
                        double heightFor(int n) => widthFor(n) * 86 / 59 + 19;
                        while (cols < maxCols &&
                            (target / cols).ceil() * (heightFor(cols) + gap) -
                                    gap >
                                area.maxHeight) {
                          cols++;
                        }
                        final cardWidth = widthFor(cols);
                        return GridView.builder(
                          primary: false,
                          padding: EdgeInsets.zero,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                mainAxisExtent: heightFor(cols),
                                crossAxisSpacing: gap,
                                mainAxisSpacing: gap,
                              ),
                          itemCount: cards.length,
                          itemBuilder: (context, index) {
                            final card = cards[index];
                            final extra =
                                card.isFusion ||
                                card.isSynchro ||
                                card.isXyz ||
                                card.isLink;
                            final to = zone != SidingZone.side
                                ? SidingZone.side
                                : extra
                                ? SidingZone.extra
                                : SidingZone.main;
                            return _SidingCard(
                              key: ValueKey('siding-${zone.name}-$index'),
                              card: card,
                              width: cardWidth,
                              to: to,
                              onTap: onMove == null
                                  ? null
                                  : () => onMove!(zone, to, index),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      );
    },
  );
}

class _SidingCard extends StatelessWidget {
  const _SidingCard({
    super.key,
    required this.card,
    required this.width,
    required this.to,
    required this.onTap,
  });
  final CardInfo card;
  final double width;
  final SidingZone to;
  final VoidCallback? onTap;

  String get name => card.name.isEmpty ? '${card.code}' : card.name;

  void _inspect(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: DuelTheme.panel,
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 610, maxHeight: 410),
          child: LayoutBuilder(
            builder: (context, box) {
              final w = math.min(
                box.maxWidth * .40,
                math.max(0.0, box.maxHeight - 24) * 59 / 86,
              );
              return Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    CardWidget(code: card.code, width: w),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: CloseButton(color: DuelTheme.textBody),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: DuelTheme.display.copyWith(
                                      fontSize: 18,
                                    ),
                                  ),
                                  const Divider(
                                    color: DuelTheme.panelBorder,
                                    height: 24,
                                  ),
                                  Text(
                                    card.desc,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.55,
                                      color: DuelTheme.textBody,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final destination = switch (to) {
      SidingZone.main => '主卡组',
      SidingZone.extra => '额外卡组',
      SidingZone.side => '副卡组',
    };
    return Tooltip(
      triggerMode: TooltipTriggerMode.manual,
      message: onTap == null ? name : '$name → $destination',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap ?? () => _inspect(context),
          onLongPress: () => _inspect(context),
          onSecondaryTap: () => _inspect(context),
          borderRadius: BorderRadius.circular(4),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    CardWidget(code: card.code, width: width, radius: 3),
                    if (to != SidingZone.side && onTap != null)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: const BoxDecoration(
                            color: DuelTheme.panelGlass,
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(5),
                            ),
                          ),
                          child: Text(
                            to == SidingZone.extra ? '→ 额外' : '→ 主',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: to == SidingZone.extra
                                  ? DuelTheme.gold
                                  : DuelTheme.aqua,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 19,
                child: Center(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: DuelTheme.textBody,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
