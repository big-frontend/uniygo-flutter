part of 'select_prompt.dart';

/// MSG_SELECT_COUNTER：选择移除指示物的数量与分布。
/// [counterRequired] 为需移除的指示物总数（msg.min）。
final class CounterPrompt extends SelectPrompt {
  const CounterPrompt({
    this.options = const [],
    this.counterRequired = 0,
  });

  final List<SelectOption> options;

  final int counterRequired;

  /// 指示物分配由专用弹窗承载，不参与就地选择。
  @override
  bool get supportsInlineSelect => false;

  @override
  String defaultHintText(int selectedCount) =>
      '选择要移除的指示物（共 $counterRequired 个）';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  CounterPrompt copyWith({
    List<SelectOption>? options,
    int? counterRequired,
  }) => CounterPrompt(
        options: options ?? this.options,
        counterRequired: counterRequired ?? this.counterRequired,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CounterPrompt &&
          other.options == options &&
          other.counterRequired == counterRequired;

  @override
  int get hashCode => Object.hash(
    options,
    counterRequired,
  );
}
