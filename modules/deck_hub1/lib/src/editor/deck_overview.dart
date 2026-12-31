import 'package:biz/theme/duel_theme.dart';
import 'package:flutter/material.dart';

import '../deck_theme.dart';
import '../widgets/deck_overview_layout.dart';
import 'editor_board.dart';
import 'editor_rules.dart';

export '../widgets/deck_overview_layout.dart' show DeckOverviewLayout;

class DeckOverview extends StatelessWidget {
  const DeckOverview({
    super.key,
    required this.deck,
    required this.zone,
    required this.onSelect,
    required this.cardBuilder,
  });
  final DeckEditState deck;
  final DeckZone zone;
  final ValueChanged<DeckZone> onSelect;
  final Widget Function(DeckZone zone, int index, double width) cardBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final plan = DeckOverviewLayout.fit(
        bounds.biggest,
        deck,
        MediaQuery.textScalerOf(context).scale(14) / 14,
      );
      Widget section(DeckZone z) {
        final cards = deck.zoneOf(z);
        final side = z == DeckZone.side;
        final selected = zone == z;
        final color = side ? DuelColors.gold : DuelColors.accent;
        return EditorDropArea(
          zone: z,
          child: Column(
            key: Key('deck-overview-${z.name}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                color: selected
                    ? color.withValues(alpha: .085)
                    : DuelColors.surface,
                child: Semantics(
                  selected: selected,
                  button: true,
                  child: InkWell(
                    key: Key('deck-editor-zone-${z.name}'),
                    onTap: () => onSelect(side && selected ? DeckZone.main : z),
                    child: Container(
                      height: plan.headerHeight,
                      padding: EdgeInsets.symmetric(horizontal: plan.inset),
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(color: DuelColors.borderSoft),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 14,
                            color: selected || side
                                ? color
                                : DuelColors.accentDim,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            z.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DeckCenterTheme.textStyle(
                              14,
                              color: selected ? color : DuelColors.textPrimary,
                              weight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${deck.zoneCount(z)}/${z.capacity}',
                            style: DeckCenterTheme.textStyle(
                              12,
                              color: selected
                                  ? color
                                  : DuelColors.textSecondary,
                              weight: FontWeight.w600,
                            ),
                          ),
                          if (z != DeckZone.main) const Spacer(),
                          if (side)
                            Tooltip(
                              message: selected ? '取消加入副卡组' : '加入副卡组',
                              child: Icon(
                                selected
                                    ? Icons.toggle_on_rounded
                                    : Icons.toggle_off_outlined,
                                color: selected ? color : DuelColors.textMuted,
                                size: 26,
                              ),
                            ),
                          if (z == DeckZone.main)
                            Expanded(
                              child: Text(
                                zone == DeckZone.side ? '加入副卡组' : '自动分区',
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DeckCenterTheme.textStyle(
                                  12,
                                  color: zone == DeckZone.side
                                      ? DuelColors.gold
                                      : DuelColors.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: cards.isEmpty
                    ? z == DeckZone.main
                          ? const EmptyDeckZone(zone: DeckZone.main)
                          : Center(
                              child: Text(
                                '${z.label}为空',
                                style: DeckCenterTheme.textStyle(
                                  13,
                                  color: DuelColors.textMuted,
                                ),
                              ),
                            )
                    : SingleChildScrollView(
                        key: PageStorageKey('overview-scroll-${z.name}'),
                        primary: false,
                        padding: plan.gridPadding(z),
                        child: Wrap(
                          spacing: plan.gap,
                          runSpacing: plan.gap,
                          children: [
                            for (int i = 0; i < cards.length; i++)
                              SizedBox(
                                width: plan.cardWidth(z),
                                height: plan.cardHeight(z),
                                child: cardBuilder(z, i, plan.cardWidth(z)),
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        );
      }

      return ColoredBox(color: DuelColors.panel, child: plan.arrange(section));
    },
  );
}
