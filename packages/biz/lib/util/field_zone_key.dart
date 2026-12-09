import 'package:duelink/duelink.dart';

import '../duel/states/field_card.dart';
import '../duel/states/select/select_prompt.dart';

/// 可直接点击的己方手牌选项。
bool isMyHandOption(SelectOption option, int myController) =>
    option.zone == CARD_ZONE_HAND && option.controller == myController;

/// 场上区域（怪兽区 / 魔陷区；EMZ 与场地魔法归一化后也落在这两个区）。
bool isOnFieldZone(SelectOption option) =>
    option.zone == CARD_ZONE_MZONE || option.zone == CARD_ZONE_SZONE;
Set<int> handSequencesOf(Iterable<SelectOption> options, int myController) => {
  for (final option in options)
    if (isMyHandOption(option, myController)) option.sequence,
};
/// 选择题面的候选项；不携带候选项的变体为空表。
List<SelectOption> optionsOf(SelectPrompt? select) => select?.options ?? const <SelectOption>[];
/// 选项对应的卡槽 key。
///
/// 选项自带 controller/zone/sequence，这里只做一次转换，避免各处手拼。
String optionZoneKey(SelectOption option) =>
    zoneKeyOf(option.controller, option.zone, option.sequence);

Set<String> fieldKeysOf(Iterable<SelectOption> options) => {
  for (final option in options)
    if (isOnFieldZone(option)) optionZoneKey(option),
};

/// 场上卡槽 key（`controller_zone_sequence`）的编解码。
/// 场上卡定位、就地选择高亮、槽位点击回调等跨层共用的 key 格式
/// 统一收敛在这里，不要在外层手工拼字符串。
String zoneKeyOf(int controller, int zone, int sequence) =>
    '${controller}_${zone}_$sequence';

/// [FieldCard] 的卡槽标识，等价于 [FieldCard.zoneKey]。
String fieldSlotId(FieldCard card) =>
    zoneKeyOf(card.controller, card.zone, card.sequence);

/// 解析卡槽 key；格式非法时返回 null。
({int controller, int zone, int sequence})? parseZoneKey(String key) {
  final parts = key.split('_');
  if (parts.length != 3) return null;
  final controller = int.tryParse(parts[0]);
  final zone = int.tryParse(parts[1]);
  final sequence = int.tryParse(parts[2]);
  if (controller == null || zone == null || sequence == null) return null;
  return (controller: controller, zone: zone, sequence: sequence);
}
