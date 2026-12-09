part of 'select_prompt.dart';

/// MSG_SELECT_EFFECTYN：是否发动指定卡的效果（带卡图的是/否确认）。
/// [options] 只携带被问询的那张卡，供 UI 取卡图。
final class EffectYnPrompt extends SelectPrompt {
  const EffectYnPrompt({
    this.options = const [],
  });

  final List<SelectOption> options;

  /// 交互不在手牌/场上（由弹窗承载），不参与就地选择。
  @override
  bool get supportsInlineSelect => false;

  @override
  String defaultHintText(int selectedCount) => '请选择 1 张卡';

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  EffectYnPrompt copyWith({
    List<SelectOption>? options,
  }) => EffectYnPrompt(
        options: options ?? this.options,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EffectYnPrompt &&
          other.options == options;

  @override
  int get hashCode => options.hashCode;
}
