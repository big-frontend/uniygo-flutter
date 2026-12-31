part of 'select_prompt.dart';

/// MSG_ANNOUNCE_ATTRIB：宣言属性（地/水/炎/风/光/暗/神）。
final class AnnounceAttribPrompt extends SelectPrompt {
  const AnnounceAttribPrompt({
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
  AnnounceAttribPrompt copyWith({
    List<SelectOption>? options,
  }) => AnnounceAttribPrompt(
        options: options ?? this.options,
        requiredCount: requiredCount,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AnnounceAttribPrompt &&
          other.options == options && other.requiredCount == requiredCount;

  @override
  int get hashCode => Object.hash(options, requiredCount);
}
