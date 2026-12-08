part of 'select_prompt.dart';

/// MSG_ANNOUNCE_NUMBER：从候选数值中宣言一个（如「名推理」宣言等级）。
final class AnnounceNumberPrompt extends SelectPrompt {
  const AnnounceNumberPrompt({
    this.options = const [],
  });

  final List<SelectOption> options;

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
