import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:resource_data/card_info.dart';
import 'banlist_status_badge.dart';
import 'package:biz/widgets/card_detail_inspector.dart';

class CardGridView extends StatelessWidget {
  final List<CardInfo> cards;
  final String? Function(CardInfo card) banlistStatusOf;

  /// 兼容旧调用签名；图片统一由 biz 的 CardImage 按卡密加载。
  final String Function(int code)? cardImageUrlOf;
  final void Function(CardInfo card) onAddCard;

  const CardGridView({
    super.key,
    required this.cards,
    required this.banlistStatusOf,
    this.cardImageUrlOf,
    required this.onAddCard,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (cards.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              size: 64,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              '无搜索结果',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        childAspectRatio: 591 / 825,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: cards.length,
      itemBuilder: (context, index) {
        final card = cards[index];
        return _CardGridItem(
          card: card,
          banlistStatusOf: banlistStatusOf,
          onAddCard: onAddCard,
        );
      },
    );
  }
}

class _CardGridItem extends StatelessWidget {
  final CardInfo card;
  final String? Function(CardInfo card) banlistStatusOf;
  final void Function(CardInfo card) onAddCard;

  const _CardGridItem({
    required this.card,
    required this.banlistStatusOf,
    required this.onAddCard,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final banlistStatus = banlistStatusOf(card);

    return LongPressDraggable<CardInfo>(
      data: card,
      feedback: Material(
        color: Colors.transparent,
        child: Opacity(
          opacity: 0.8,
          child: Container(
            width: 80,
            height: 112,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 8,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: CardImage(
                code: card.code,
                width: 80,
                height: 112,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.3,
        child: _buildCardContent(context, theme, banlistStatus),
      ),
      onDragStarted: () {
        // 拖拽开始
      },
      child: InkWell(
        onTap: () {
          onAddCard(card);
        },
        onDoubleTap: () {
          showDialog<void>(
            context: context,
            barrierColor: Colors.black54,
            builder: (dialogContext) {
              final screen = MediaQuery.sizeOf(dialogContext);
              return Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: math.min(screen.width - 32, 460),
                  height: math.min(screen.height - 32, 600),
                  child: CardDetailInspector(
                    code: card.code,
                    info: card,
                    banlistStatus: banlistStatus,
                    onClose: () => Navigator.of(dialogContext).pop(),
                  ),
                ),
              );
            },
          );
        },
        borderRadius: BorderRadius.circular(8),
        child: _buildCardContent(context, theme, banlistStatus),
      ),
    );
  }

  Widget _buildCardContent(
    BuildContext context,
    ThemeData theme,
    String? banlistStatus,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.dividerColor, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, constraints) => CardImage(
                        code: card.code,
                        width: constraints.maxWidth,
                        height: constraints.maxHeight,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  if (banlistStatus != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: BanlistCornerBadge(status: banlistStatus),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Text(
              card.name,
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
