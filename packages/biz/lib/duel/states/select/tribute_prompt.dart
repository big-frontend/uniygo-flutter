part of 'select_prompt.dart';

/// MSG_SELECT_TRIBUTE：选择上级召唤/效果要解放的怪兽。
final class TributePrompt extends SelectPrompt {
  const TributePrompt({
    this.options = const [],
    this.min = 1,
    this.max = 1,
  });

  final List<SelectOption> options;

  final int min;

  final int max;

  /// 解放选择可就地选择（高亮场上怪兽）。
  @override
  bool get supportsInlineSelect => true;

  @override
  int get selectionMin => min;

  @override
  int get selectionMax => max;

  @override
  String defaultHintText(int selectedCount) => max == 1
      ? '请选择解放的怪兽'
      : '选择解放的怪兽 ($selectedCount/$max)';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  TributePrompt copyWith({
    List<SelectOption>? options,
    int? min,
    int? max,
  }) => TributePrompt(
        options: options ?? this.options,
        min: min ?? this.min,
        max: max ?? this.max,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TributePrompt &&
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
