part of 'select_prompt.dart';

/// MSG_ANNOUNCE_RACE：宣言种族（战士/魔法师/龙等）。
final class AnnounceRacePrompt extends SelectPrompt {
  const AnnounceRacePrompt({
    this.options = const [],
    this.requiredCount = 1,
  });

  final List<SelectOption> options;
  final int requiredCount;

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
        requiredCount: requiredCount,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AnnounceRacePrompt &&
          other.options == options && other.requiredCount == requiredCount;

  @override
  int get hashCode => Object.hash(options, requiredCount);
}
