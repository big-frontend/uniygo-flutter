part of 'select_prompt.dart';

/// MSG_SELECT_UNSELECT_CARD：在候选卡中切换勾选（重选效果对象等），
/// 点卡即向服务端切换，满足条件后「完成」确认。
///
/// [initialSelectedIndices] 为服务端已勾选的选项下标（重开题面时同步），
/// [finishable] 控制「完成」按钮是否可用。
final class UnselectPrompt extends SelectPrompt {
  const UnselectPrompt({
    this.options = const [],
    this.min = 1,
    this.max = 1,
    this.finishable = false,
    this.initialSelectedIndices = const [],
  });

  final List<SelectOption> options;

  final int min;

  final int max;

  final bool finishable;

  final List<int> initialSelectedIndices;

  /// 解除选择可就地选择（点卡即向服务端切换勾选）。
  @override
  bool get supportsInlineSelect => true;

  @override
  int get selectionMin => min;

  @override
  int get selectionMax => max;

  @override
  String defaultHintText(int selectedCount) =>
      '已选择 $selectedCount 张卡，点卡切换，满足条件后完成';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  UnselectPrompt copyWith({
    List<SelectOption>? options,
    int? min,
    int? max,
    bool? finishable,
    List<int>? initialSelectedIndices,
  }) => UnselectPrompt(
        options: options ?? this.options,
        min: min ?? this.min,
        max: max ?? this.max,
        finishable: finishable ?? this.finishable,
        initialSelectedIndices:
            initialSelectedIndices ?? this.initialSelectedIndices,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UnselectPrompt &&
          other.options == options &&
          other.min == min &&
          other.max == max &&
          other.finishable == finishable &&
          other.initialSelectedIndices == initialSelectedIndices;

  @override
  int get hashCode => Object.hash(
    options,
    min,
    max,
    finishable,
    initialSelectedIndices,
  );

  /// 解除选择的「完成」按钮显隐由服务端下发（finishable）。
  @override
  bool get needsFinishAction => finishable;
}
