import '../../duel_room_layout.dart';
import '../../theme/duel_theme.dart';
import '../../widgets/arena.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';

import 'package:resource_data/deck_info.dart';

class DeckSelector extends StatelessWidget {
  final bool enabled;
  final List<DeckInfo> decks;

  /// 卡组列表首载是否仍在进行（区分「加载中」与「真空」）。
  final bool deckListLoading;
  final String? selectedDeckName;

  /// 自身玩家类型（非观战即决斗者，tag 模式座位 2/3 为
  /// player3/player4，同样算决斗者）。
  final PlayerType selfType;
  final ValueChanged<String?>? onSelectDeck;
  final VoidCallback? onEditDeck;
  final List<String>? invalidationResult;

  /// 禁限/同名规则下需要移除的不合规卡牌张数。
  final int? invalidationCardCount;

  /// 录制按钮（与编辑按钮水平排列）。
  final Widget? recordingToggle;

  const DeckSelector({
    super.key,
    this.enabled = true,
    required this.decks,
    this.deckListLoading = false,
    required this.selectedDeckName,
    required this.selfType,
    required this.onSelectDeck,
    this.onEditDeck,
    this.invalidationResult,
    this.invalidationCardCount,
    this.recordingToggle,
  });

  @override
  Widget build(BuildContext context) {
    if (!selfType.isDuelist) return const SizedBox.shrink();
    final spec = DuelRoomLayout.of(context);
    final s = spec.stageBodyScale;
    // A rename can leave the last selected name pointing to a missing deck.
    final deck = decks.where((d) => d.deckName == selectedDeckName).firstOrNull;
    final invalid = invalidationResult?.isNotEmpty == true;
    final checkColor = invalid
        ? DuelTheme.danger
        : invalidationResult == null
        ? DuelTheme.textSecondary
        : DuelTheme.ready;
    final invalidCards =
        invalidationCardCount ?? invalidationResult?.length ?? 0;
    final checkLabel = Text(
      invalid
          ? invalidCards > 0
                ? '卡组不合规（$invalidCards 张卡）'
                : '卡组不合规（${invalidationResult!.length} 项）'
          : invalidationResult == null
          ? '卡组未校验'
          : '卡组合规',
      style: TextStyle(color: checkColor, fontSize: 13 * s),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ArenaSection(
          Icons.style_outlined,
          '出战卡组',
          trailing: deck == null
              ? null
              : invalid
              ? InkWell(
                  onTap: enabled ? onEditDeck : null,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    child: checkLabel,
                  ),
                )
              : checkLabel,
        ),
        SizedBox(height: 12 * s),
        if (decks.isEmpty)
          Text(
            deckListLoading ? '卡组加载中…' : '没有可用卡组，请先在主页创建卡组',
            style: TextStyle(color: DuelTheme.textSecondary, fontSize: 14 * s),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: DuelTheme.background.withAlpha(155),
                    border: Border.all(color: DuelTheme.panelBorder),
                  ),
                  padding: EdgeInsets.symmetric(horizontal: 14 * s),
                  child: DropdownButton<String>(
                    value: deck?.deckName,
                    hint: Text(
                      '选择卡组',
                      style: TextStyle(
                        color: DuelTheme.textSecondary,
                        fontSize: 16 * s,
                      ),
                    ),
                    underline: const SizedBox.shrink(),
                    isExpanded: true,
                    icon: Icon(
                      enabled ? Icons.expand_more_rounded : Icons.lock_outline,
                      size: 20 * s,
                      color: DuelTheme.gold,
                    ),
                    dropdownColor: DuelTheme.panelHigh,
                    style: DefaultTextStyle.of(context).style.copyWith(
                      color: Colors.white,
                      fontSize: 16 * s,
                      fontWeight: FontWeight.w600,
                    ),
                    items: [
                      for (final d in decks)
                        DropdownMenuItem(
                          value: d.deckName,
                          child: Text(
                            d.deckName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: enabled ? onSelectDeck : null,
                  ),
                ),
              ),
              if (recordingToggle != null) ...[
                SizedBox(width: 6 * s),
                recordingToggle!,
              ],
              if (deck != null) ...[
                SizedBox(width: 4 * s),
                IconButton(
                  tooltip: '编辑当前卡组',
                  onPressed: enabled ? onEditDeck : null,
                  style: IconButton.styleFrom(
                    backgroundColor: DuelTheme.panelHigh,
                    disabledForegroundColor: DuelTheme.textMuted,
                    foregroundColor: DuelTheme.gold,
                  ),
                  icon: Icon(Icons.edit_outlined, size: 20 * s),
                ),
              ],
            ],
          ),
          if (deck != null) ...[
            SizedBox(height: 12 * s),
            Wrap(
              spacing: 24 * s,
              runSpacing: 6 * s,
              children: [
                _count('主卡', deck.mainCount, s),
                _count('额外', deck.extraCount, s),
                _count('副卡', deck.sideCount, s),
              ],
            ),
          ],
        ],
      ],
    );
  }

  Widget _count(String label, int count, double s) => Text.rich(
    TextSpan(
      text: '$label  ',
      style: TextStyle(color: DuelTheme.textSecondary, fontSize: 13 * s),
      children: [
        TextSpan(
          text: '$count',
          style: TextStyle(
            color: DuelTheme.textBody,
            fontSize: 15 * s,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}
