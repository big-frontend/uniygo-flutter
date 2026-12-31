import 'package:biz/theme/duel_theme.dart';
import 'package:flutter/material.dart';

import '../deck_theme.dart';
import 'card_search_filter.dart';

/// 怪兽属性筛选选项（值 = attribute 位掩码）。
const List<(String, int)> _attributeOptions = [
  ('地', 0x01),
  ('水', 0x02),
  ('炎', 0x04),
  ('风', 0x08),
  ('光', 0x10),
  ('暗', 0x20),
  ('神', 0x40),
];

/// 怪兽种族筛选选项（值 = race 位掩码）。
const List<(String, int)> _raceOptions = [
  ('战士', 0x1),
  ('魔法师', 0x2),
  ('天使', 0x4),
  ('恶魔', 0x8),
  ('不死', 0x10),
  ('机械', 0x20),
  ('水族', 0x40),
  ('炎族', 0x80),
  ('岩石', 0x100),
  ('鸟兽', 0x200),
  ('植物', 0x400),
  ('昆虫', 0x800),
  ('雷族', 0x1000),
  ('龙', 0x2000),
  ('兽', 0x4000),
  ('兽战士', 0x8000),
  ('恐龙', 0x10000),
  ('鱼', 0x20000),
  ('海龙', 0x40000),
  ('爬虫类', 0x80000),
  ('念动力', 0x100000),
  ('幻神', 0x200000),
  ('创造神', 0x400000),
  ('幻龙', 0x800000),
  ('电子界', 0x1000000),
  ('幻兽神', 0x2000000),
];

const List<(String, int)> _monsterTypeOptions = [
  ('通常怪兽', 0x10),
  ('效果怪兽', 0x20),
  ('仪式怪兽', 0x80),
  ('融合怪兽', 0x40),
  ('同调怪兽', 0x2000),
  ('超量怪兽', 0x800000),
  ('灵摆怪兽', 0x1000000),
  ('连接怪兽', 0x4000000),
];

/// 魔法子类（值 0 = 通常魔法，其余为 type 标志位）。
const List<(String, int)> _spellTypeOptions = [
  ('通常', 0),
  ('速攻', 0x10000),
  ('永续', 0x20000),
  ('装备', 0x40000),
  ('场地', 0x80000),
  ('仪式', 0x80),
];

/// 陷阱子类（值 0 = 通常陷阱，其余为 type 标志位）。
const List<(String, int)> _trapTypeOptions = [
  ('通常', 0),
  ('永续', 0x20000),
  ('反击', 0x100000),
];

extension CardCategoryLabel on CardCategory {
  String get label => switch (this) {
    CardCategory.monster => '怪兽',
    CardCategory.spell => '魔法',
    CardCategory.trap => '陷阱',
  };
}

const _elements = [
  (Icons.terrain_rounded, Color(0xFFE1AE76)),
  (Icons.water_drop_rounded, Color(0xFF6EB6FF)),
  (Icons.local_fire_department_rounded, Color(0xFFFF8369)),
  (Icons.air_rounded, Color(0xFF67DBC2)),
  (Icons.light_mode_rounded, DuelColors.gold),
  (Icons.dark_mode_rounded, Color(0xFFBF9AFF)),
  (Icons.auto_awesome_rounded, DuelColors.textPrimary),
];

/// 弹窗只编辑本地草稿。点击应用才向编辑器提交，返回或关闭不影响卡池。
class CardFilterDialog extends StatefulWidget {
  const CardFilterDialog({super.key, required this.initial});
  final CardSearchFilter initial;

  @override
  State<CardFilterDialog> createState() => _CardFilterDialogState();
}

class _CardFilterDialogState extends State<CardFilterDialog> {
  late CardSearchFilter _draft = widget.initial;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 510;
    return Theme(
      data: DeckCenterTheme.theme,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 24,
          vertical: compact ? 8 : 24,
        ),
        constraints: const BoxConstraints(maxWidth: 976, maxHeight: 520),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: DuelColors.borderPanel),
          borderRadius: BorderRadius.circular(14),
        ),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final split = bounds.maxWidth >= 520;
            final inset = compact ? 9.0 : 24.0;
            final spacing = compact ? 4.0 : 9.0;
            final groupGap = compact ? 6.0 : 18.0;
            // 横屏尽量一次呈现全部选项，过矮窗口只滚动条件区域。
            final height = compact
                ? ((bounds.maxHeight - 181) / 5).clamp(31.0, 38.0)
                : 46.0;
            Widget group(
              String title,
              List<(String, int)> options,
              Set<int> selected,
              int columns,
              CardSearchFilter Function(Set<int>) update, {
              bool elements = false,
            }) {
              return _OptionGroup(
                title: title,
                options: options,
                selected: selected,
                maxColumns: columns,
                elements: elements,
                spacing: spacing,
                height: height,
                compact: compact,
                onToggle: (value) {
                  final next = {...selected};
                  if (!next.add(value)) next.remove(value);
                  setState(() => _draft = update(next));
                },
              );
            }

            final monster = Column(
              children: [
                group(
                  '怪兽属性',
                  _attributeOptions,
                  _draft.attributes,
                  7,
                  (values) =>
                      _draft.copyWith(monster: true, attributes: values),
                  elements: true,
                ),
                SizedBox(height: groupGap),
                group(
                  '怪兽种族',
                  _raceOptions,
                  _draft.races,
                  7,
                  (values) => _draft.copyWith(monster: true, races: values),
                ),
              ],
            );
            final other = Column(
              children: [
                group(
                  '怪兽召唤方式',
                  _monsterTypeOptions,
                  _draft.monsterTypes,
                  4,
                  (values) =>
                      _draft.copyWith(monster: true, monsterTypes: values),
                ),
                SizedBox(height: groupGap),
                group(
                  '魔法种类',
                  _spellTypeOptions,
                  _draft.spellTypes,
                  3,
                  (values) => _draft.copyWith(spell: true, spellTypes: values),
                ),
                SizedBox(height: groupGap),
                group(
                  '陷阱种类',
                  _trapTypeOptions,
                  _draft.trapTypes,
                  4,
                  (values) => _draft.copyWith(trap: true, trapTypes: values),
                ),
              ],
            );
            final separateCategories =
                !split || bounds.maxWidth < 240 + 300 * scale;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ColoredBox(
                  color: DuelColors.surface,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: inset,
                      right: 6,
                      top: compact ? 2 : 8,
                      bottom: compact ? 2 : 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.tune_rounded,
                          color: DuelColors.accent,
                          size: 22,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            '卡池筛选',
                            style: DeckCenterTheme.textStyle(
                              compact ? 17 : 20,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!separateCategories) ...[
                          _categories(),
                          const SizedBox(
                            height: 22,
                            child: VerticalDivider(
                              width: 24,
                              color: DuelColors.borderPanel,
                            ),
                          ),
                        ],
                        IconButton(
                          tooltip: '关闭',
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: DuelColors.textSecondary,
                          ),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, color: DuelColors.borderSoft),
                Flexible(
                  child: SingleChildScrollView(
                    key: const Key('card-filter-scroll'),
                    padding: EdgeInsets.symmetric(
                      horizontal: inset,
                      vertical: compact ? 6 : 18,
                    ),
                    child: Column(
                      children: [
                        if (separateCategories) ...[
                          _categories(),
                          SizedBox(height: groupGap),
                        ],
                        if (split)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 12, child: monster),
                              SizedBox(width: inset * 1.5),
                              Expanded(flex: 8, child: other),
                            ],
                          )
                        else ...[
                          monster,
                          SizedBox(height: groupGap),
                          other,
                        ],
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, color: DuelColors.borderSoft),
                _footer(inset, compact, bounds.maxWidth),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _categories() => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final category in CardCategory.values)
        _CategoryButton(
          category: category,
          selected: _draft.includes(category),
          onTap: () => setState(() => _draft = _draft.toggleCategory(category)),
        ),
    ],
  );

  String get _summary {
    final labels = <String>[];
    void add(List<(String, int)> options, Set<int> selected, String suffix) {
      for (final (name, code) in options) {
        if (selected.contains(code)) {
          labels.add(name.startsWith(suffix) ? name : '$name$suffix');
        }
      }
    }

    if (_draft.monster &&
        _draft.attributes.isEmpty &&
        _draft.races.isEmpty &&
        _draft.monsterTypes.isEmpty) {
      labels.add('全部怪兽');
    }
    add(_attributeOptions, _draft.attributes, '属性');
    add(_raceOptions, _draft.races, '');
    add(_monsterTypeOptions, _draft.monsterTypes, '');
    if (_draft.spell && _draft.spellTypes.isEmpty) labels.add('全部魔法');
    add(_spellTypeOptions, _draft.spellTypes, '魔法');
    if (_draft.trap && _draft.trapTypes.isEmpty) labels.add('全部陷阱');
    add(_trapTypeOptions, _draft.trapTypes, '陷阱');
    return labels.isEmpty ? '仅按关键词搜索' : labels.join('  ·  ');
  }

  Widget _footer(double inset, bool compact, double width) {
    final count = _draft.conditionCount;
    final small = width < 460;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: inset,
        vertical: compact ? 2 : 10,
      ),
      child: Row(
        children: [
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: DuelColors.textSecondary,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              minimumSize: const Size(64, 40),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: () => setState(() => _draft = CardSearchFilter.defaults),
            icon: const Icon(Icons.restart_alt_rounded, size: 20),
            label: const Text('重置'),
          ),
          if (!small) ...[
            const SizedBox(width: 18),
            Expanded(
              child: Tooltip(
                message: _summary,
                child: Text(
                  _summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DeckCenterTheme.textStyle(
                    13,
                    color: DuelColors.textMuted,
                  ),
                ),
              ),
            ),
          ] else
            const Spacer(),
          const SizedBox(width: 12),
          FilledButton(
            key: const Key('card-filter-apply'),
            style: FilledButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              minimumSize: const Size(64, 40),
              padding: EdgeInsets.symmetric(horizontal: small ? 12 : 22),
            ),
            onPressed: () => Navigator.pop(context, _draft),
            child: Text(count == 0 ? '应用筛选' : '应用筛选  ($count)'),
          ),
        ],
      ),
    );
  }
}

class _CategoryButton extends StatelessWidget {
  const _CategoryButton({
    required this.category,
    required this.selected,
    required this.onTap,
  });
  final CardCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? DuelColors.accent : DuelColors.textSecondary;
    return Semantics(
      checked: selected,
      child: TextButton.icon(
        key: Key('card-filter-${category.name}'),
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: color,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          backgroundColor: selected
              ? DuelColors.surfaceRaised
              : Colors.transparent,
        ),
        icon: Icon(
          selected
              ? Icons.check_box_rounded
              : Icons.check_box_outline_blank_rounded,
          size: 17,
        ),
        label: Text(category.label),
      ),
    );
  }
}

class _OptionGroup extends StatelessWidget {
  const _OptionGroup({
    required this.title,
    required this.options,
    required this.selected,
    required this.maxColumns,
    required this.spacing,
    required this.height,
    required this.compact,
    required this.elements,
    required this.onToggle,
  });
  final String title;
  final List<(String, int)> options;
  final Set<int> selected;
  final int maxColumns;
  final double spacing;
  final double height;
  final bool compact;
  final bool elements;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final font = compact
        ? (options == _monsterTypeOptions ? 12.0 : 13.0)
        : 14.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 3,
              height: 12,
              decoration: BoxDecoration(
                color: DuelColors.gold,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 7),
            Text(
              title,
              style: DeckCenterTheme.textStyle(
                font,
                height: 1.25,
                weight: FontWeight.w600,
              ),
            ),
            if (selected.isNotEmpty) ...[
              const SizedBox(width: 7),
              Text(
                '${selected.length}',
                style: DeckCenterTheme.textStyle(12, color: DuelColors.accent),
              ),
            ],
            const SizedBox(width: 10),
            const Expanded(child: Divider(color: DuelColors.borderSoft)),
          ],
        ),
        SizedBox(height: compact ? 4 : 10),
        LayoutBuilder(
          builder: (context, bounds) {
            final glyph = MediaQuery.textScalerOf(context).scale(font);
            // 陷阱怪兽比同组的其他标签长，窄横屏只为末项留出额外宽度。
            final longest = options
                .take(options.length - 1)
                .fold<int>(
                  0,
                  (n, item) => item.$1.length > n ? item.$1.length : n,
                );
            final minWidth = elements ? glyph + 31 : glyph * longest + 7;
            final fullWidth =
                (bounds.maxWidth - (maxColumns - 1) * spacing) / maxColumns;
            final extra = (glyph * options.last.$1.length + 7 - fullWidth)
                .clamp(0.0, double.infinity);
            final widenLast =
                options.length == maxColumns &&
                fullWidth - extra / (maxColumns - 1) >= minWidth;
            final cellMin = options.last.$1.length > longest
                ? glyph * options.last.$1.length + 7
                : minWidth;
            final columns = widenLast
                ? maxColumns
                : ((bounds.maxWidth + spacing) / (cellMin + spacing))
                      .floor()
                      .clamp(1, maxColumns);
            final width = widenLast
                ? fullWidth - extra / (maxColumns - 1)
                : (bounds.maxWidth - (columns - 1) * spacing) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final (index, option) in options.indexed)
                  SizedBox(
                    width: widenLast && index == options.length - 1
                        ? fullWidth + extra
                        : width,
                    height: height,
                    child: _choice(index, option, font),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _choice(int index, (String, int) option, double font) {
    final (label, value) = option;
    final active = selected.contains(value);
    return Semantics(
      selected: active,
      child: TextButton(
        key: Key('filter-$title-$label'),
        onPressed: () => onToggle(value),
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: active
              ? DuelColors.inkOnAccent
              : DuelColors.textPrimary,
          backgroundColor: active
              ? DuelColors.accent
              : DuelColors.surfaceRaised.withValues(alpha: .60),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          side: BorderSide(
            color: active ? DuelColors.accent : DuelColors.borderSoft,
          ),
          textStyle: DeckCenterTheme.textStyle(
            font,
            weight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (elements) ...[
              Icon(
                _elements[index].$1,
                size: 16,
                color: active ? DuelColors.inkOnAccent : _elements[index].$2,
              ),
              const SizedBox(width: 4),
            ],
            Text(label, maxLines: 1),
          ],
        ),
      ),
    );
  }
}
