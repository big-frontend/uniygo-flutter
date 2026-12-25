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
const List<String> kRuleMasterRules = ['MR 2020', 'MR 2019', '新大师规则'];
const List<String> kRuleLps = ['4000', '8000', '12000'];
const List<String> kRuleHands = ['4', '5', '6'];
const List<String> kRuleDraws = ['1', '2', '3'];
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
  selected: v.master.clamp(0, kRuleMasterRules.length - 1),
  onSelected: (i) => onChanged(v.copyWith(master: i)),
);

RuleRowSpec lpRow(RoomRuleConfig v, ValueChanged<RoomRuleConfig> onChanged) =>
    RuleRowSpec(
      key: 'lp',
      label: '初始 LP',
      options: const [],
      selected: 0,
      value: v.lp,
      min: 1,
      max: 99999,
      onValueChanged: (n) => onChanged(v.copyWith(lp: n)),
    );

RuleRowSpec handRow(RoomRuleConfig v, ValueChanged<RoomRuleConfig> onChanged) =>
    RuleRowSpec(
      key: 'hand',
      label: '初始手牌',
      options: const [],
      selected: 0,
      value: v.hand,
      min: 1,
      max: 40,
      onValueChanged: (n) => onChanged(v.copyWith(hand: n)),
    );

RuleRowSpec drawRow(RoomRuleConfig v, ValueChanged<RoomRuleConfig> onChanged) =>
    RuleRowSpec(
      key: 'draw',
      label: '每回合抽卡',
      options: const [],
      selected: 0,
      value: v.draw,
      min: 0,
      max: 35,
      onValueChanged: (n) => onChanged(v.copyWith(draw: n)),
    );

RuleRowSpec timeRow(RoomRuleConfig v, ValueChanged<RoomRuleConfig> onChanged) =>
    RuleRowSpec(
      key: 'time',
      label: '每回合时限（秒）',
      options: const [],
      selected: 0,
      value: v.time,
      min: 60,
      max: 999,
      onValueChanged: (n) => onChanged(v.copyWith(time: n)),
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
