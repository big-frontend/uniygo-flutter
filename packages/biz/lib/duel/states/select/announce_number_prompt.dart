part of 'select_prompt.dart';

/// MSG_ANNOUNCE_NUMBER：从候选数值中宣言一个（如「名推理」宣言等级）。
final class AnnounceNumberPrompt extends SelectPrompt {
  const AnnounceNumberPrompt({
    this.options = const [],
  });

  final List<SelectOption> options;

  /// 交互不在手牌/场上（由弹窗承载），不参与就地选择。
  @override
  bool get supportsInlineSelect => false;

  @override
  String defaultHintText(int selectedCount) => '请选择 1 张卡';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  AnnounceNumberPrompt copyWith({
    List<SelectOption>? options,
  }) => AnnounceNumberPrompt(
        options: options ?? this.options,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AnnounceNumberPrompt &&
          other.options == options;

  @override
  int get hashCode => options.hashCode;
}
