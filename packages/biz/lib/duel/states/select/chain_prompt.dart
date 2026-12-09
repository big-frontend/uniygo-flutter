part of 'select_prompt.dart';

/// MSG_SELECT_CHAIN：连锁题面，选择要发动连锁的卡；
/// 响应 -1 表示放弃连锁。
///
/// 保留 [min]：非强制连锁（forced=false）下发 0，强制连锁下发 1，
/// 与既有的「min==1 即单选」判定口径保持一致。
final class ChainPrompt extends SelectPrompt {
  const ChainPrompt({
    this.options = const [],
    this.min = 1,
  });

  final List<SelectOption> options;

  final int min;

  /// 连锁题可就地选择（高亮手牌/场上卡，点卡即发动）。
  @override
  bool get supportsInlineSelect => true;

  @override
  int get selectionMin => min;

  @override
  String defaultHintText(int selectedCount) => '选择要发动连锁的卡';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  ChainPrompt copyWith({
    List<SelectOption>? options,
    int? min,
  }) => ChainPrompt(
        options: options ?? this.options,
        min: min ?? this.min,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChainPrompt &&
          other.options == options &&
          other.min == min;

  @override
  int get hashCode => Object.hash(
    options,
    min,
  );

  @override
  String? cancelLabel({required bool cancelable}) =>
      cancelable ? '不连锁' : null;
}
