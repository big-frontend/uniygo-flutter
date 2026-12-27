import 'package:flutter/material.dart';

import 'package:duel_room1/field/widgets/card/card_widget.dart';
import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/widgets/responsive_panel.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_DECK,
        CARD_ZONE_EXTRA,
        CARD_ZONE_GRAVE,
        CARD_ZONE_HAND,
        CARD_ZONE_MZONE,
        CARD_ZONE_REMOVED,
        CARD_ZONE_SZONE;
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 选卡弹窗（MSG_SELECT_CARD / TRIBUTE / UNSELECT 等卡选窗口）。
///
/// 横滚卡片列表多选：点卡切换勾选（带来源徽标/选中描边），满足 min~max
/// 后「确认」回传下标列表 [onSelect]；unselect 窗口
/// （[UnselectPrompt.immediateSingleToggle]）点卡即回传单卡、「完成」回传空列表结束。
///
/// 与 [PositionSelector] 不合并的原因：本组件是有状态的多选确认流，
/// PositionSelector 是无状态的单选即回传，选择语义、回调签名
/// （`List<int>` vs `int position`）、卡片呈现（徽标/描边 vs 旋转/卡背
/// 预览）均不同构；可共用的仅面板外壳样式，强行合并只会得到两套
/// 互斥参数的 union API。
class CardSelector extends StatefulWidget {
  final SelectPrompt select;
  final void Function(List<int> indices) onSelect;
  final VoidCallback onCancel;
  final void Function(int code) onInspectCard;

  /// 当前玩家（响应方）在引擎侧的 controller 编号（0/1）。
  /// 用于把选项的 controller 翻译成「我方/对方」来源徽标
  /// （题面本身不再持有 player 字段）。
  final int myController;

  /// 作答槽位序号（SelectState.generation）：变化即代表进入了新一次作答，
  /// 勾选状态需要重置。题面自身不再携带该字段。
  final int generation;

  /// 作答槽位是否可取消（SelectState.cancelable）：决定是否显示「取消」。
  final bool cancelable;

  /// 可选连锁是否允许按顺序多选；关闭时点选单个连锁立即回包（默认关闭）。
  final bool chainMultiSelect;

  /// 自定义确认门槛（SUM 窗口按引擎 sum_check 判定合计合法性）；
  /// null 时回退到「勾选数 >= 该窗口的张数下限」。
  final bool Function(Set<int> selectedIndices)? selectionValidator;

  const CardSelector({
    super.key,
    required this.select,
    required this.onSelect,
    required this.onCancel,
    required this.onInspectCard,
    required this.myController,
    this.generation = 0,
    this.cancelable = false,
    this.chainMultiSelect = false,
    this.selectionValidator,
  });

  @override
  State<CardSelector> createState() => _CardSelectorState();
}

class _CardSelectorState extends State<CardSelector> {
  final List<int> _selectedIndices = [];

  // ──────────────────────────────────────────
  // 选择窗口字段解构（Phase B：不再读基类过渡 getter，改为对具体变体做
  // 模式匹配；未携带该字段的变体取「无此字段」时的中性值，与迁移前一致）。
  // ──────────────────────────────────────────

  /// 候选卡：卡选窗口各自持有该字段，其余变体为空表。
  List<SelectOption> get _options => switch (widget.select) {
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

  /// 张数下限：携带数量约束的变体各自持有该字段，其余变体为 1。
  int get _min => switch (widget.select) {
    CardPrompt(:final min) ||
    ChainPrompt(:final min) ||
    PlacePrompt(:final min) ||
    TributePrompt(:final min) ||
    UnselectPrompt(:final min) ||
    SumPrompt(:final min) ||
    SortPrompt(:final min) => min,
    _ => 1,
  };

  /// 张数上限：携带数量约束的变体各自持有该字段，其余变体为 1。
  int get _max => switch (widget.select) {
    ChainPrompt(:final options) => options.length,
    CardPrompt(:final max) ||
    PlacePrompt(:final max) ||
    TributePrompt(:final max) ||
    UnselectPrompt(:final max) ||
    SumPrompt(:final max) ||
    SortPrompt(:final max) => max,
    _ => 1,
  };

  /// 点卡即回包的逐张 toggle 语义：只有 unselect 窗口具有。
  bool get _immediateToggle => switch (widget.select) {
    UnselectPrompt() => true,
    _ => false,
  };

  /// 「完成」按钮是否可用：只有 unselect 窗口携带该字段。
  bool get _finishable => switch (widget.select) {
    UnselectPrompt(:final finishable) => finishable,
    _ => false,
  };

  /// 已勾选的选项下标：只有 unselect 窗口携带该字段（重开窗口时同步）。
  List<int> get _initialSelectedIndices => switch (widget.select) {
    UnselectPrompt(:final initialSelectedIndices) => initialSelectedIndices,
    _ => const <int>[],
  };

  /// 多选项连锁且开启多选：按发动顺序勾选后确认。
  bool get _orderedChain =>
      widget.select is ChainPrompt &&
      _options.length > 1 &&
      widget.chainMultiSelect;

  /// 多选项连锁且关闭多选：点一个连锁立即回包。
  bool get _singleChainSelect =>
      widget.select is ChainPrompt &&
      _options.length > 1 &&
      !widget.chainMultiSelect;

  /// 确认按钮门槛：有自定义校验（SUM 合计）走校验，否则按张数下限。
  bool get _canConfirm {
    if (_orderedChain) {
      return _selectedIndices.isNotEmpty;
    }
    final validator = widget.selectionValidator;
    if (validator != null) return validator(_selectedIndices.toSet());
    return _selectedIndices.length >= _min;
  }

  @override
  void initState() {
    super.initState();
    _resetSelectionFromWidget();
  }

  @override
  void didUpdateWidget(covariant CardSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.generation != widget.generation) {
      _resetSelectionFromWidget();
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = DuelRoomLayout.of(context);
    final s = spec.uiScale;
    final spacing = 8.0 * s;
    final tap = spec.selectorButtonHeight;
    return ResponsivePanel(
      maxWidth: 640 * s,
      maxHeight: 620 * s,
      wrapWidth: false,
      header: Text(
        _title(),
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: Colors.white,
          fontSize: 15 * s,
          fontWeight: FontWeight.w700,
        ),
      ),
      body: GridView.builder(
        shrinkWrap: true,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: spec.gridColumns,
          childAspectRatio: 59 / 86,
          mainAxisSpacing: spacing,
          crossAxisSpacing: spacing,
        ),
        itemCount: _options.length,
        itemBuilder: (context, index) => _buildCardItem(index, s),
      ),
      actions: Wrap(
        alignment: WrapAlignment.center,
        runAlignment: WrapAlignment.center,
        spacing: 12 * s,
        children: [
          if (widget.cancelable)
            TextButton(
              onPressed: widget.onCancel,
              style: TextButton.styleFrom(
                minimumSize: Size(spec.selectorButtonWidth, tap),
                textStyle: TextStyle(fontSize: 14 * s),
              ),
              child: Text(
                widget.select is ChainPrompt ? '不连锁' : '取消',
                style: const TextStyle(color: Colors.red),
              ),
            ),
          if (!_immediateToggle && !_singleChainSelect) ...[
            ElevatedButton(
              onPressed: _canConfirm ? _confirmSelection : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _canConfirm
                    ? DuelTheme.accent
                    : Colors.grey.shade800,
                foregroundColor: _canConfirm
                    ? Colors.black
                    : Colors.grey.shade500,
                disabledBackgroundColor: Colors.grey.shade800,
                disabledForegroundColor: Colors.grey.shade500,
                minimumSize: Size(spec.selectorButtonWidth, tap),
                textStyle: TextStyle(fontSize: 14 * s),
              ),
              child: const Text('确认'),
            ),
          ],
          if (_immediateToggle && _finishable) ...[
            ElevatedButton(
              onPressed: _selectedIndices.length >= _min
                  ? _finishImmediateSelection
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: _selectedIndices.length >= _min
                    ? DuelTheme.accent
                    : Colors.grey.shade800,
                foregroundColor: _selectedIndices.length >= _min
                    ? Colors.black
                    : Colors.grey.shade500,
                disabledBackgroundColor: Colors.grey.shade800,
                disabledForegroundColor: Colors.grey.shade500,
                minimumSize: Size(spec.selectorButtonWidth, tap),
                textStyle: TextStyle(fontSize: 14 * s),
              ),
              child: const Text('完成'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCardItem(int index, double s) {
    final option = _options[index];
    final selected = _selectedIndices.contains(index);
    final source = _sourceLabel(option);
    final optionLabel = option.label?.isNotEmpty == true
        ? option.label!
        : option.code > 0
        ? '卡片 ${option.code}'
        : '未知卡片';
    return Semantics(
      key: ValueKey('card-selector-option-$index'),
      button: true,
      enabled: true,
      selected: selected,
      label: '选择并查看 $optionLabel${source == null ? '' : '，来源$source'}',
      excludeSemantics: true,
      child: InkWell(
        excludeFromSemantics: true,
        borderRadius: BorderRadius.circular(4),
        onTap: () {
          widget.onInspectCard(option.code);
          if (_immediateToggle || _singleChainSelect) {
            widget.onSelect([index]);
            return;
          }
          _toggleSelection(index);
        },
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 59 / 86,
                    child: option.code > 0
                        ? LayoutBuilder(
                            builder: (context, constraints) => CardWidget(
                              code: option.code,
                              width: constraints.maxWidth,
                              height: constraints.maxHeight,
                              selected: selected,
                              borderWidth: 3,
                              radius: 4,
                            ),
                          )
                        : _buildEmptySlotPlaceholder(),
                  ),
                ),
              ),
              // 卡片来源徽标（墓地/卡组/场上…）：选卡弹窗里多张同名/陌生卡
              // 并列时，玩家无法分辨每张卡来自哪里（如「活死人的呼声」选墓地、
              // 「增援」选卡组）。option 的 zone/controller 即线格式位置。
              if (widget.select is! OptionPrompt)
                Positioned(top: 2, left: 2, child: _buildSourceBadge(option)),
              if (selected && _orderedChain)
                Positioned(
                  right: 2,
                  top: 2,
                  child: CircleAvatar(
                    radius: 13,
                    backgroundColor: const Color(0xff00efff),
                    child: Text(
                      '${_selectedIndices.indexOf(index) + 1}',
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              if (!selected)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: Colors.black.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ),
              if (option.label != null &&
                  option.label!.isNotEmpty &&
                  widget.select is OptionPrompt)
                Positioned(
                  bottom: 4,
                  left: 4,
                  right: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${index + 1}. ${option.label}',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10 * s,
                        height: 1.25,
                      ),
                      // 效果选项文案来自 cards.cdb 的 str1~16，可能较长，
                      // 放宽行数保证完整可读。
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _title() {
    if (_orderedChain) {
      return "按发动顺序选择连锁，可多选（已选 ${_selectedIndices.length}）";
    }
    if (_singleChainSelect) {
      return '选择要发动的连锁';
    }
    if (_immediateToggle) {
      return '已选择 ${_selectedIndices.length} 张卡，继续点卡切换，满足条件后完成';
    }
    // SUM 窗口按合计数值选卡而非张数：max==0（精确合计）时没有张数上限，
    // 展示「min-max 张」会误导。
    switch (widget.select) {
      case SumPrompt(:final sumTarget, :final sumExact):
        return sumExact
            ? '选择合计恰为 $sumTarget 的卡（已选 ${_selectedIndices.length} 张）'
            : '选择合计达到 $sumTarget 的卡（已选 ${_selectedIndices.length} 张）';
      default:
        break;
    }
    return '选择 $_min-$_max 张卡 (${_selectedIndices.length}/$_max)';
  }

  void _toggleSelection(int index) {
    setState(() {
      if (_selectedIndices.contains(index)) {
        _selectedIndices.remove(index);
        // max<=0（SUM 精确合计窗口）表示无张数上限，不能按 0 上限拦截，
        // 否则一张都选不了、窗口又不可取消，对局卡死。
      } else if (_max <= 0 || _selectedIndices.length < _max) {
        _selectedIndices.add(index);
      }
    });
  }

  void _confirmSelection() {
    widget.onSelect(List<int>.of(_selectedIndices));
  }

  void _finishImmediateSelection() {
    widget.onSelect(const []);
  }

  void _resetSelectionFromWidget() {
    _selectedIndices
      ..clear()
      ..addAll(_initialSelectedIndices);
  }

  Widget _buildEmptySlotPlaceholder() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.grey.shade700, width: 1),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.blueGrey.shade800, Colors.blueGrey.shade900],
        ),
      ),
      child: const Center(
        child: Icon(Icons.add, color: Colors.white24, size: 24),
      ),
    );
  }

  /// 卡片来源徽标：区域名（墓地/卡组/…），卡属于对方时加「对方」前缀。
  Widget _buildSourceBadge(SelectOption option) {
    final label = option.overlaySequence != null
        ? option.label
        : _sourceLabel(option);
    if (label == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: const Color(0x5500F0FF), width: 0.8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF9AEFFF),
          fontSize: 8,
          height: 1.2,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  /// zone（CARD_ZONE_* 位掩码）+ controller → 中文来源标签。
  /// 位置未知（zone==0，如部分 option/chain 回退形状）时返回 null 不显示。
  String? _sourceLabel(SelectOption option) {
    final zone = switch (option.zone) {
      CARD_ZONE_DECK => '卡组',
      CARD_ZONE_HAND => '手牌',
      CARD_ZONE_MZONE => '怪兽区',
      CARD_ZONE_SZONE => '魔陷区',
      CARD_ZONE_GRAVE => '墓地',
      CARD_ZONE_REMOVED => '除外',
      CARD_ZONE_EXTRA => '额外',
      _ => null,
    };
    if (zone == null) return null;
    // controller 与本机不同 = 对方的卡。
    return option.controller != widget.myController ? '对方$zone' : zone;
  }
}
