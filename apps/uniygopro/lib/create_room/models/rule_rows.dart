import 'package:flutter/foundation.dart';

import '../models/room_rule_config.dart';
import 'rule_row_spec.dart';

/// 规则面板共用的选项表（与设计稿一致）。
const List<String> kRuleModes = ['单局', '三局两胜', '双打 2v2'];
const List<String> kRuleCardRules = [
  'OCG',
  'TCG',
  'OT 混',
  '自制卡',
  '专有卡禁止',
  '所有卡片',
];
const List<String> kRuleMasterRules = [
  '大师规则1',
  '大师规则2',
  '大师规则3',
  '新大师规则',
  '大师规则2020',
];

/// 大师规则版本的官方说明（点击「大师规则」旁 ? 查看）。
const String kMasterRuleTooltip =
    '大师规则版本说明（MR1～MR5）\n'
    '• 大师规则1（MR1）：2008年同步召唤时期的基础大师规则。\n'
    '• 大师规则2（MR2）：2011年引入超量召唤，取消起动效果优先权。\n'
    '• 大师规则3（MR3）：2014年引入灵摆召唤与灵摆区域，先攻第一回合不抽卡。\n'
    '• 新大师规则（MR4）：2017年引入连接召唤与额外怪兽区；额外卡组的融合·同调·超量·灵摆怪兽须特殊召唤到额外怪兽区或连接怪兽所指向的区域，灵摆区域并入魔法陷阱区。\n'
    '• 大师规则2020（MR5）：融合·同调·超量怪兽从额外卡组特殊召唤可放到主要怪兽区；灵摆·连接怪兽仍受额外怪兽区或连接箭头限制。';
const List<int> kRuleLpValues = [4000, 8000, 12000, 16000];
const List<String> kRuleTimes = [
  '60 秒',
  '120 秒',
  '180 秒',
  '300 秒',
  '600 秒',
  '999 秒',
];

/// 「无限制」→ 0 秒。
int ruleTimeSeconds(String label) =>
    int.tryParse(label.replaceAll(' 秒', '')) ?? 0;

int ruleTimeIndex(int seconds) {
  final i = kRuleTimes.indexWhere((t) => ruleTimeSeconds(t) == seconds);
  return i >= 0 ? i : kRuleTimes.length - 1;
}

RuleRowSpec cardRuleRow(
  RoomRuleConfig v,
  ValueChanged<RoomRuleConfig> onChanged,
) => RuleRowSpec(
  key: 'rule',
  label: '卡片允许',
  options: kRuleCardRules,
  selected: v.rule.clamp(0, kRuleCardRules.length - 1),
  onSelected: (i) => onChanged(v.copyWith(rule: i)),
);

RuleRowSpec masterRuleRow(
  RoomRuleConfig v,
  ValueChanged<RoomRuleConfig> onChanged,
) => RuleRowSpec(
  key: 'master',
  label: '大师规则',
  options: kRuleMasterRules,
  selected: (v.master.clamp(1, 5)) - 1,
  tooltip: kMasterRuleTooltip,
  onSelected: (i) => onChanged(v.copyWith(master: i + 1)),
);

/// 数值类条目统一走滚轮拨盘：把可选值映射为等长文案列表。
///
/// 当前已保存的值若不在预设列表中，会临时并入列表，避免旧配置无法展示。
RuleRowSpec _numericRow({
  required String key,
  required String label,
  required List<int> values,
  required int current,
  required ValueChanged<int> onChanged,
  String Function(int value)? labelOf,
}) {
  final list = [...values];
  if (!list.contains(current)) {
    list.add(current);
    list.sort();
  }
  return RuleRowSpec(
    key: key,
    label: label,
    options: [for (final value in list) labelOf?.call(value) ?? '$value'],
    selected: list.indexOf(current),
    wheel: true,
    onSelected: (i) => onChanged(list[i]),
  );
}

RuleRowSpec lpRow(RoomRuleConfig v, ValueChanged<RoomRuleConfig> onChanged) =>
    _numericRow(
      key: 'lp',
      label: '初始 LP',
      values: kRuleLpValues,
      current: v.lp,
      onChanged: (n) => onChanged(v.copyWith(lp: n)),
    );

RuleRowSpec handRow(RoomRuleConfig v, ValueChanged<RoomRuleConfig> onChanged) =>
    _numericRow(
      key: 'hand',
      label: '初始手牌',
      values: [for (var i = 1; i <= 40; i++) i],
      current: v.hand,
      onChanged: (n) => onChanged(v.copyWith(hand: n)),
    );

RuleRowSpec drawRow(RoomRuleConfig v, ValueChanged<RoomRuleConfig> onChanged) =>
    _numericRow(
      key: 'draw',
      label: '每回合抽卡',
      values: [for (var i = 0; i <= 35; i++) i],
      current: v.draw,
      onChanged: (n) => onChanged(v.copyWith(draw: n)),
    );

RuleRowSpec timeRow(RoomRuleConfig v, ValueChanged<RoomRuleConfig> onChanged) =>
    _numericRow(
      key: 'time',
      label: '每回合时限',
      values: [for (final t in kRuleTimes) ruleTimeSeconds(t)],
      current: v.time,
      onChanged: (n) => onChanged(v.copyWith(time: n)),
      labelOf: (seconds) => '$seconds 秒',
    );

RuleRowSpec banlistRow(
  RoomRuleConfig v,
  ValueChanged<RoomRuleConfig> onChanged,
  List<String> labels,
) {
  return RuleRowSpec(
    key: 'banlist',
    label: '禁限卡表',
    options: labels,
    selected: labels.isEmpty ? 0 : v.banlist.clamp(0, labels.length - 1),
    onSelected: (i) => onChanged(v.copyWith(banlist: i)),
  );
}

RuleRowSpec modeRow(
  RoomRuleConfig v,
  ValueChanged<RoomRuleConfig> onChanged, {
  List<String> options = kRuleModes,
  List<int> values = const [0, 1, 2],
}) {
  final selected = values.indexOf(v.mode);
  return RuleRowSpec(
    key: 'mode',
    label: '赛制',
    options: options,
    selected: selected >= 0 ? selected : 0,
    onSelected: (i) => onChanged(
      v.copyWith(
        mode: values[i],
        lp: v.lp == (v.mode == 2 ? 16000 : 8000)
            ? (values[i] == 2 ? 16000 : 8000)
            : v.lp,
      ),
    ),
  );
}

RuleRowSpec envRow(
  RoomRuleConfig v,
  ValueChanged<RoomRuleConfig> onChanged,
  List<String> names,
) => RuleRowSpec(
  key: 'env',
  label: '环境',
  options: names,
  selected: names.isEmpty ? 0 : v.env.clamp(0, names.length - 1),
  onSelected: (i) => onChanged(v.copyWith(env: i)),
);

RuleRowSpec serverRow(List<String> names, int env) => RuleRowSpec(
  key: 'server',
  label: '服务器',
  options: [
    if (names.isNotEmpty) names[env.clamp(0, names.length - 1)] else '—',
  ],
  selected: 0,
);

/// 大师规则 / LP / 手牌 / 抽卡 / 时限（三个页签通用）。
List<RuleRowSpec> baseRuleRows(
  RoomRuleConfig v,
  ValueChanged<RoomRuleConfig> onChanged, {
  bool includeCardRule = true,
}) => [
  if (includeCardRule) cardRuleRow(v, onChanged),
  masterRuleRow(v, onChanged),
  lpRow(v, onChanged),
  handRow(v, onChanged),
  drawRow(v, onChanged),
  timeRow(v, onChanged),
];
