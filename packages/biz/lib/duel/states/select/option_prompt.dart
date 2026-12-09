part of 'select_prompt.dart';

/// MSG_SELECT_OPTION：从若干效果选项中选一项。
final class OptionPrompt extends SelectPrompt {
  const OptionPrompt({
    this.options = const [],
  });

  final List<SelectOption> options;

  /// 交互不在手牌/场上（由弹窗承载），不参与就地选择。
  @override
  bool get supportsInlineSelect => false;

  @override
  String defaultHintText(int selectedCount) => '请选择 1 张卡';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  OptionPrompt copyWith({
    List<SelectOption>? options,
  }) => OptionPrompt(
        options: options ?? this.options,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OptionPrompt &&
          other.options == options;

  @override
  int get hashCode => options.hashCode;
}
