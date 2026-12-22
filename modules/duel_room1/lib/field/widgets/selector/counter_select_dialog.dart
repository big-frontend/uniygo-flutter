import 'package:flutter/material.dart';

import 'package:duel_room1/field/widgets/card/card_widget.dart';
import 'package:duel_room1/layout/responsive_panel.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 指示物移除选择弹窗（MSG_SELECT_COUNTER）。
///
/// 不与 CardSelector 共用的原因：引擎（playerop.cpp select_counter）要求的
/// 应答是「每卡一个移除计数」——窗口顺序的完整 int16 列表、各值 ≤ 该卡
/// 可用指示物数（[SelectOption.level]）、总和恰好等于
/// [CounterPrompt.counterRequired]，而不是「选哪几张卡」的下标列表。
/// 每张卡一行：卡图 + 步进器（0..该卡指示物数），实时显示合计，
/// 合计达标才允许确认。引擎的 counter 窗口不可取消，故无取消按钮。
class CounterSelectDialog extends StatefulWidget {
  final SelectPrompt select;
  final void Function(List<int> counts) onSelect;
  final void Function(int code) onInspectCard;

  const CounterSelectDialog({
    super.key,
    required this.select,
    required this.onSelect,
    required this.onInspectCard,
  });

  @override
  State<CounterSelectDialog> createState() => _CounterSelectDialogState();
}

class _CounterSelectDialogState extends State<CounterSelectDialog> {
  late List<int> _counts = List.filled(_options.length, 0);

  // ──────────────────────────────────────────
  // 指示物窗口字段解构（Phase B：不再读基类过渡 getter，改为对 counter
  // 变体做模式匹配；非 counter 窗口取该字段缺失时的中性值）。
  // ──────────────────────────────────────────

  /// 候选卡（[SelectOption.level] 为该卡当前可用指示物数）。
  List<SelectOption> get _options => switch (widget.select) {
    CounterPrompt(:final options) => options,
    _ => const <SelectOption>[],
  };

  /// 需要移除的指示物总数。
  int get _counterRequired => switch (widget.select) {
    CounterPrompt(:final counterRequired) => counterRequired,
    _ => 0,
  };

  int get _sum => _counts.fold(0, (a, b) => a + b);

  @override
  void didUpdateWidget(covariant CounterSelectDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.select, widget.select)) {
      _counts = List.filled(_options.length, 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final required = _counterRequired;
    final satisfied = _sum == required;
    return ResponsivePanel(
      maxWidth: 520,
      maxHeight: 560,
      wrapWidth: false,
      header: Text(
        '选择要移除的指示物（合计 $_sum/$required）',
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      body: ListView.separated(
        shrinkWrap: true,
        itemCount: _options.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (context, index) => _buildRow(index),
      ),
      actions: Center(
        child: ElevatedButton(
          onPressed: satisfied
              ? () => widget.onSelect(List<int>.of(_counts))
              : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: satisfied
                ? DuelTheme.accent
                : Colors.grey.shade800,
            foregroundColor: satisfied ? Colors.black : Colors.grey.shade500,
            disabledBackgroundColor: Colors.grey.shade800,
            disabledForegroundColor: Colors.grey.shade500,
            minimumSize: const Size(44, 44),
          ),
          child: const Text('确认'),
        ),
      ),
    );
  }

  Widget _buildRow(int index) {
    final option = _options[index];
    final max = option.level ?? 0;
    final count = _counts[index];
    return Row(
      children: [
        Semantics(
          key: ValueKey('counter-inspect-$index'),
          button: true,
          label: '查看卡片',
          excludeSemantics: true,
          onTap: () => widget.onInspectCard(option.code),
          child: InkWell(
            onTap: () => widget.onInspectCard(option.code),
            child: SizedBox(
              width: 44,
              height: 64,
              child: Center(
                child: CardWidget(
                  code: option.code,
                  width: 44,
                  height: 64,
                  radius: 4,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            '可用指示物 $max 个',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
        Semantics(
          key: ValueKey('counter-decrease-$index'),
          button: true,
          enabled: count > 0,
          label: '减少该卡指示物',
          excludeSemantics: true,
          onTap: count > 0
              ? () => setState(() => _counts[index] = count - 1)
              : null,
          child: IconButton(
            tooltip: '减少该卡指示物',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: const Icon(Icons.remove_circle_outline, size: 22),
            color: Colors.white70,
            disabledColor: Colors.white24,
            onPressed: count > 0
                ? () => setState(() => _counts[index] = count - 1)
                : null,
          ),
        ),
        SizedBox(
          key: ValueKey('counter-count-$index'),
          width: 28,
          child: Text(
            '$count',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Semantics(
          key: ValueKey('counter-increase-$index'),
          button: true,
          enabled: count < max && _sum < _counterRequired,
          label: '增加该卡指示物',
          excludeSemantics: true,
          onTap: count < max && _sum < _counterRequired
              ? () => setState(() => _counts[index] = count + 1)
              : null,
          child: IconButton(
            tooltip: '增加该卡指示物',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: const Icon(Icons.add_circle_outline, size: 22),
            color: Colors.white70,
            disabledColor: Colors.white24,
            // 单卡上限 = 该卡可用指示物数；全局合计不得超过需移除总数
            // （超过的回包会被本地校验与服务端双双拒绝）。
            onPressed: count < max && _sum < _counterRequired
                ? () => setState(() => _counts[index] = count + 1)
                : null,
          ),
        ),
      ],
    );
  }
}
