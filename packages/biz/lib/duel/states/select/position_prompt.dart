part of 'select_prompt.dart';

/// MSG_SELECT_POSITION：选择怪兽的表示形式
/// （表侧/里侧 × 攻击/守备）。
final class PositionPrompt extends SelectPrompt {
  const PositionPrompt({
    this.options = const [],
  });

  final List<SelectOption> options;

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  PositionPrompt copyWith({
    List<SelectOption>? options,
  }) => PositionPrompt(
        options: options ?? this.options,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PositionPrompt &&
          other.options == options;

  @override
  int get hashCode => options.hashCode;
}
