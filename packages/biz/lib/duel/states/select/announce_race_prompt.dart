part of 'select_prompt.dart';

/// MSG_ANNOUNCE_RACE：宣言一个种族（战士/魔法师/龙等）。
final class AnnounceRacePrompt extends SelectPrompt {
  const AnnounceRacePrompt({
    this.options = const [],
  });

  final List<SelectOption> options;

  /// 交互不在手牌/场上（由弹窗承载），不参与就地选择。
  @override
  bool get supportsInlineSelect => false;

  @override
  String defaultHintText(int selectedCount) => '请选择 1 张卡';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  AnnounceRacePrompt copyWith({
    List<SelectOption>? options,
  }) => AnnounceRacePrompt(
        options: options ?? this.options,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AnnounceRacePrompt &&
          other.options == options;

  @override
  int get hashCode => options.hashCode;
}
