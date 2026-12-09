part of 'select_prompt.dart';

/// MSG_SORT_CARD：调整若干张卡的顺序（如卡组顶部的回放顺序）。
///
/// 保留 [min]/[max]：两者都等于 msg.count（必须排完全部候选才能提交），
/// 弹窗按 max 限制勾选上限、按 min 判定可提交。
final class SortPrompt extends SelectPrompt {
  const SortPrompt({
    this.options = const [],
    this.min = 1,
    this.max = 1,
  });

  final List<SelectOption> options;

  final int min;

  final int max;

  /// 排序题由弹窗承载，不参与就地选择。
  @override
  bool get supportsInlineSelect => false;

  @override
  int get selectionMin => min;

  @override
  int get selectionMax => max;

  @override
  String defaultHintText(int selectedCount) =>
      max == 1 ? '请选择 1 张卡' : '选择 $min-$max 张卡 ($selectedCount/$max)';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  SortPrompt copyWith({
    List<SelectOption>? options,
    int? min,
    int? max,
  }) => SortPrompt(
        options: options ?? this.options,
        min: min ?? this.min,
        max: max ?? this.max,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SortPrompt &&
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
