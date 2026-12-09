part of 'select_prompt.dart';

/// MSG_SELECT_CARD：从若干张卡中选 min~max 张（效果取对象等）。
final class CardPrompt extends SelectPrompt {
  const CardPrompt({
    this.options = const [],
    this.min = 1,
    this.max = 1,
  });

  final List<SelectOption> options;

  final int min;

  final int max;

  /// 选择卡片可就地选择（高亮手牌/场上卡）。
  @override
  bool get supportsInlineSelect => true;

  @override
  int get selectionMin => min;

  @override
  int get selectionMax => max;

  @override
  String defaultHintText(int selectedCount) =>
      max == 1 ? '请选择 1 张卡' : '选择 $min-$max 张卡 ($selectedCount/$max)';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  CardPrompt copyWith({
    List<SelectOption>? options,
    int? min,
    int? max,
  }) => CardPrompt(
        options: options ?? this.options,
        min: min ?? this.min,
        max: max ?? this.max,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardPrompt &&
          other.options == options &&
          other.min == min &&
          other.max == max;

  @override
  int get hashCode => Object.hash(
    options,
    min,
    max,
  );
}
