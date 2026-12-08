part of 'select_prompt.dart';

/// MSG_SELECT_PLACE / MSG_SELECT_DISFIELD：选择卡的放置位置
/// （召唤/盖放到哪个区域），可放置槽位高亮后直接点选。
///
/// 保留 [min]/[max]：多位放置（如灵摆刻度、MSG_SELECT_DISFIELD）
/// 由 msg.count 下发，单槽位回包会被服务端 MSG_RETRY。
final class PlacePrompt extends SelectPrompt {
  const PlacePrompt({
    this.options = const [],
    this.min = 1,
    this.max = 1,
  });

  final List<SelectOption> options;

  final int min;

  final int max;

  /// 只拷贝题面自有字段；作答槽位元数据在 [SelectState] 上。
  PlacePrompt copyWith({
    List<SelectOption>? options,
    int? min,
    int? max,
  }) => PlacePrompt(
        options: options ?? this.options,
        min: min ?? this.min,
        max: max ?? this.max,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlacePrompt &&
          other.options == options &&
          other.min == min &&
          other.max == max;

  @override
  int get hashCode => Object.hash(
    options,
    min,
    max,
  );
}
