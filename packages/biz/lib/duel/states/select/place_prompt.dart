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

  /// 放置选择不走「点手牌/场上卡」的就地选择，而是高亮可放置槽位后点槽位。
  @override
  bool get supportsInlineSelect => false;

  @override
  int get selectionMin => min;

  @override
  int get selectionMax => max;

  @override
  String defaultHintText(int selectedCount) => options.length <= 1
      ? '请选择放置区域'
      : '请选择放置区域（可选 ${options.length} 处）';

  /// 可放置槽位 key 集合：选项里的怪兽区/魔陷区（含额外怪兽区）映射成
  /// 场地槽位 key（`controller_zone_sequence`）。
  @override
  Set<String> get placeTargetKeys => {
        for (final option in options)
          if (option.zone == CARD_ZONE_MZONE || option.zone == CARD_ZONE_SZONE)
            zoneKeyOf(option.controller, option.zone, option.sequence),
      };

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
