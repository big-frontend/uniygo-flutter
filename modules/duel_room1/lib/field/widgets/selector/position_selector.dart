import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

import 'package:duel_room1/field/widgets/card/card_widget.dart';
import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/widgets/responsive_panel.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 表示形式选择弹窗（MSG_SELECT_POSITION）。
///
/// 无状态单选：把引擎下发的可选表示形式渲染为卡片预览横排
///（守备旋转 90°、里侧显示卡背），点选即经 [onSelect] 回传位置位
///（POS_* 位掩码，如表侧攻击 0x1 / 表侧守备 0x4 / 里侧守备 0x8）。
///
/// 与 [CardSelector] 不合并的原因见 CardSelector 的类注释。
class PositionSelector extends StatelessWidget {
  final SelectPrompt? select;
  final void Function(int position) onSelect;
  const PositionSelector({super.key, this.select, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    // 表示形式候选：携带 options 的窗口变体各自持有该字段（空表兜底）。
    final options = switch (select) {
      CardPrompt(:final options) ||
      ChainPrompt(:final options) ||
      OptionPrompt(:final options) ||
      AnnounceNumberPrompt(:final options) ||
      AnnounceAttribPrompt(:final options) ||
      AnnounceRacePrompt(:final options) ||
      PositionPrompt(:final options) ||
      EffectYnPrompt(:final options) ||
      PlacePrompt(:final options) ||
      TributePrompt(:final options) ||
      UnselectPrompt(:final options) ||
      SumPrompt(:final options) ||
      CounterPrompt(:final options) ||
      SortPrompt(:final options) => options,
      _ => const <SelectOption>[],
    };
    final s = DuelRoomLayout.of(context).uiScale;
    return ResponsivePanel(
      maxWidth: 520 * s,
      maxHeight: 250 * s,
      wrapWidth: false,
      header: Text(
        '选择表示形式',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white, fontSize: 14 * s),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final option in options)
                  _buildPositionItem(option, constraints.maxHeight, s),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPositionItem(
    SelectOption option,
    double availableHeight,
    double s,
  ) {
    final position = option.position ?? 0;
    final itemHeight = math.max(
      44.0,
      math.min(184.0 * s, availableHeight),
    );
    return InkWell(
      onTap: () => onSelect(position),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 100 * s,
        height: itemHeight,
        margin: EdgeInsets.symmetric(horizontal: 4 * s),
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: 100 * s,
                padding: EdgeInsets.all(4 * s),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: DuelTheme.accent.withValues(alpha: 0.55),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x3300F0FF),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: _buildPreviewCard(option.code, position),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (itemHeight >= 88) ...[
              const SizedBox(height: 4),
              SizedBox(
                height: 32 * s,
                child: Text(
                  option.label ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12 * s,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _isFacedown(int position) => (position & 0x0A) != 0;

  bool _isDefense(int position) => (position & 0x0C) != 0;

  Widget _buildPreviewCard(int code, int position) {
    const cardWidth = 92.0;
    const cardHeight = 132.0;
    final isDefense = _isDefense(position);
    // 里侧画卡背、表侧画卡图：与场上/手牌同一套卡面（CardWidget）。
    final child = CardWidget(
      code: code,
      width: cardWidth,
      height: cardHeight,
      faceDown: _isFacedown(position),
      radius: 4,
      showCodeFallback: false,
    );
    if (!isDefense) return child;
    // 用 RotatedBox 真正交换布局宽高（132×92），再交给外层 FittedBox
    // 等比缩放；不要用 Transform.rotate + 固定小 SizedBox + 二次 FittedBox，
    // 那会把守备预览压成很小的一张（实际布局仍按 92×132，再乘 0.74）。
    return RotatedBox(quarterTurns: 1, child: child);
  }
}

@Preview(name: 'PositionSelector', size: Size(420, 240))
Widget positionSelectorPreview() => PositionSelector(
  select: const PositionPrompt(
    options: [
      SelectOption(code: 46986414, position: 0x1, label: '表侧攻击'),
      SelectOption(code: 46986414, position: 0x4, label: '表侧守备'),
      SelectOption(code: 46986414, position: 0x8, label: '里侧守备'),
    ],
  ),
  onSelect: _noop,
);

void _noop(int position) {}
