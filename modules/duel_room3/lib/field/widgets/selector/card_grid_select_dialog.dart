import 'package:flutter/material.dart';

import '../../../theme/hud_theme.dart';
import '../card/card_widget.dart';
import 'package:biz/duel/states/select/select_prompt.dart';

/// 卡网格选择对话框：modal 回退场景（选项在墓地/卡组/除外/对方手牌等
/// 不可就地点击的区域）的卡选择 UI。
///
/// 交互模式：
/// - [onImmediateTap] 非 null：点卡即回包（chain / 单选 card / unselect
///   逐张 toggle）；unselect 的「完成」经 [onSubmit] 回空列表。
/// - 否则多选：点卡切换勾选，[submitLabel] 按钮提交（[canSubmit] 可注入
///   SUM 引擎校验）。
/// - [ordered]（sort）：按点选顺序收集，选满全部选项才能提交。
class CardGridSelectDialog extends StatefulWidget {
  const CardGridSelectDialog({
    super.key,
    required this.select,
    required this.title,
    this.onImmediateTap,
    this.onSubmit,
    this.onCancel,
    this.canSubmit,
    this.submitLabel = '确认',
    this.cancelLabel = '取消',
    this.ordered = false,
  });

  final SelectPrompt select;
  final String title;

  /// 点卡即回包模式（chain / 单选 / unselect toggle）。
  final void Function(int index)? onImmediateTap;

  /// 多选/排序/完成提交：回传选项下标（ordered 时按点选顺序）。
  final void Function(List<int> indices)? onSubmit;

  /// 取消回调；null 时不显示取消按钮。
  final VoidCallback? onCancel;

  /// 多选提交可用性判定（如 SUM 合计校验）；null 时按数量 >= min 判定。
  final bool Function(Set<int> selected)? canSubmit;

  final String submitLabel;
  final String cancelLabel;

  /// 排序模式：按点选顺序收集，选满全部选项才可提交。
  final bool ordered;

  @override
  State<CardGridSelectDialog> createState() => _CardGridSelectDialogState();
}

class _CardGridSelectDialogState extends State<CardGridSelectDialog> {
  final List<int> _selected = []; // ordered 时保序；否则当集合用

  // ──────────────────────────────────────────
  // 选择窗口字段解构（Phase B：不再读基类过渡 getter，改为对具体变体做
  // 模式匹配；未携带该字段的变体取「无此字段」时的中性值，与迁移前一致）。
  // ──────────────────────────────────────────

  /// 候选项：携带 options 的变体各自持有该字段，其余变体为空表。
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

  /// SUM 精确合计模式（msg.max == 0，无张数上限）：只有 sum 窗口具有。
  bool get _sumExact => switch (widget.select) {
    SumPrompt(:final sumExact) => sumExact,
    _ => false,
  };

  /// 已勾选的选项下标：只有 unselect 窗口携带该字段（重开窗口时同步）。
  List<int> get _initialSelectedIndices => switch (widget.select) {
    UnselectPrompt(:final initialSelectedIndices) => initialSelectedIndices,
    _ => const <int>[],
  };

  @override
  void initState() {
    super.initState();
    _resetFromWidget();
  }

  @override
  void didUpdateWidget(covariant CardGridSelectDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.select, widget.select)) {
      _resetFromWidget();
    }
  }

  /// unselect 窗口重开时同步服务端已勾选状态（initialSelectedIndices）。
  void _resetFromWidget() {
    _selected
      ..clear()
      ..addAll(_initialSelectedIndices);
  }

  bool get _isImmediate => widget.onImmediateTap != null;

  bool get _canSubmit {
    if (widget.ordered) {
      return _selected.length == _options.length;
    }
    final custom = widget.canSubmit;
    if (custom != null) return custom(_selected.toSet());
    // unselect「完成」由服务端 finishable 控制；勾选数下限仍按 min。
    return _selected.length >= _min;
  }

  /// 是否显示提交按钮：unselect（immediateSingleToggle）仅在可完成时；
  /// immediate 单选/chain 无提交按钮；其余多选恒显示。
  bool get _showSubmit {
    if (widget.onSubmit == null) return false;
    if (_immediateToggle) return _finishable;
    return !_isImmediate || widget.ordered;
  }

  void _onTapCard(int index) {
    final immediate = widget.onImmediateTap;
    if (immediate != null) {
      immediate(index);
      return;
    }
    setState(() {
      if (widget.ordered) {
        // 排序：重复点选 = 移除（再点别的追加到末尾调整顺序）。
        if (_selected.contains(index)) {
          _selected.remove(index);
        } else {
          _selected.add(index);
        }
        return;
      }
      if (_selected.contains(index)) {
        _selected.remove(index);
      } else if (_selected.length < _max ||
          widget.select is SumPrompt && _sumExact) {
        _selected.add(index);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 520,
      constraints: const BoxConstraints(maxHeight: 460),
      padding: const EdgeInsets.all(16),
      decoration: HudTheme.glowPanel(radius: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.title,
            style: HudTheme.title,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Flexible(
            child: GridView.builder(
              shrinkWrap: true,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 82,
                childAspectRatio: 59 / 86,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: _options.length,
              itemBuilder: (context, index) => _buildCardItem(index),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              if (widget.onCancel != null) ...[
                TextButton(
                  onPressed: widget.onCancel,
                  child: Text(
                    widget.cancelLabel,
                    style: const TextStyle(color: HudTheme.danger),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              if (_showSubmit)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: HudTheme.cyanDim,
                    disabledBackgroundColor: Colors.grey.shade800,
                  ),
                  onPressed: _canSubmit
                      ? () => widget.onSubmit!(List<int>.of(_selected))
                      : null,
                  child: Text(
                    widget.ordered
                        ? '${widget.submitLabel} (${_selected.length}/${_options.length})'
                        : widget.submitLabel,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCardItem(int index) {
    final option = _options[index];
    final selected = _selected.contains(index);
    final order = widget.ordered && selected ? _selected.indexOf(index) + 1 : 0;
    return GestureDetector(
      onTap: () => _onTapCard(index),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 卡片本体统一走 CardWidget（图片 / 描边 / 里侧卡背一处维护）。
          CardWidget(
            code: option.code,
            width: 82,
            selected: selected,
            radius: 4,
          ),
            if (!selected && !_isImmediate)
              IgnorePointer(
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
              ),
            if (selected)
              IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: HudTheme.cyan, width: 3),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            if (order > 0)
              Positioned(
                top: 2,
                left: 2,
                child: Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: HudTheme.cyan,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$order',
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
