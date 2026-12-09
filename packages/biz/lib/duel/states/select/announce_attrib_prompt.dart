part of 'select_prompt.dart';

/// MSG_ANNOUNCE_ATTRIB：宣言一个属性（地/水/炎/风/光/暗/神）。
final class AnnounceAttribPrompt extends SelectPrompt {
  const AnnounceAttribPrompt({
    this.options = const [],
  });

  final List<SelectOption> options;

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
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AnnounceAttribPrompt &&
          other.options == options;

  @override
  int get hashCode => options.hashCode;
}
