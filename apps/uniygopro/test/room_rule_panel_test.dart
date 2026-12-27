import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniygopro/create_room/models/rule_rows.dart';
import 'package:uniygopro/create_room/widgets/room_rule_panel.dart';

void main() {
  testWidgets('规则面板可扩展自定义 key/value 条目', (tester) async {
    int? picked;
    bool? checked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              RoomRulePanel(
                title: '规则设置',
                rows: [
                  RuleRowSpec(
                    key: 'difficulty',
                    label: '难度',
                    options: const ['简单', '困难'],
                    selected: 0,
                    onSelected: (i) => picked = i,
                  ),
                ],
                checks: [
                  RuleCheckSpec(
                    key: 'extra',
                    label: '额外开关',
                    value: false,
                    onChanged: (v) => checked = v,
                  ),
                ],
                collapsed: false,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    // 自定义条目按传入的 label/options 渲染。
    expect(find.text('难度'), findsOneWidget);
    expect(find.text('简单'), findsOneWidget);
    expect(find.text('额外开关'), findsOneWidget);

    // 展开并选择“困难” → 回调索引 1。
    await tester.tap(find.text('简单'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rule-option-difficulty-1')));
    await tester.pump();
    expect(picked, 1);

    // 勾选项回调 true。
    await tester.tap(find.byKey(const ValueKey('rule-check-extra')));
    await tester.pump();
    expect(checked, isTrue);
  });

  testWidgets('只读行与底部说明：无箭头、不可点', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              RoomRulePanel(
                title: '408 固定规则',
                rows: const [
                  RuleRowSpec(
                    key: 'master',
                    label: '大师规则',
                    options: ['大师规则2020'],
                    selected: 0,
                  ),
                ],
                note: '规则由环境锁定 · 不可修改',
                height: 84,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('大师规则'), findsOneWidget);
    expect(find.text('大师规则2020'), findsOneWidget);
    expect(find.text('规则由环境锁定 · 不可修改'), findsOneWidget);

    // 只读行点击不展开选项；未提供注释时也不显示 ?。
    await tester.tap(find.text('大师规则2020'));
    await tester.pump();
    expect(find.byKey(const ValueKey('rule-option-master-0')), findsNothing);
    expect(find.byKey(const ValueKey('rule-tip-master')), findsNothing);
  });

  testWidgets('大师规则使用官方叫法，可切换 MR1/MR2 并点击 ? 查看说明', (tester) async {
    var config = const RoomRuleConfig();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Stack(
              children: [
                RoomRulePanel(
                  title: '规则设置',
                  rows: [
                    masterRuleRow(config, (v) => setState(() => config = v)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(kRuleMasterRules, ['大师规则1', '大师规则2', '大师规则3', '新大师规则', '大师规则2020']);
    expect(find.text('大师规则'), findsOneWidget);
    expect(find.text('大师规则2020'), findsOneWidget);

    // 展开选项：5 个官方名称。
    await tester.tap(find.text('大师规则2020'));
    await tester.pump();
    for (var i = 0; i < kRuleMasterRules.length; i++) {
      expect(find.byKey(ValueKey('rule-option-master-$i')), findsOneWidget);
    }
    expect(find.text('大师规则1'), findsOneWidget);
    expect(find.text('大师规则2'), findsOneWidget);
    expect(find.text('大师规则3'), findsOneWidget);
    expect(find.text('新大师规则'), findsOneWidget);

    // 选择大师规则1 → 协议值 1。
    await tester.tap(find.byKey(const ValueKey('rule-option-master-0')));
    await tester.pump();
    expect(config.master, 1);
    expect(config.duelRuleValue, 1);
    expect(find.text('大师规则1'), findsOneWidget);

    // 选择大师规则2 → 协议值 2。
    await tester.tap(find.text('大师规则1'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('rule-option-master-1')));
    await tester.pump();
    expect(config.master, 2);
    expect(config.duelRuleValue, 2);

    // 点击标签旁 ? 展示注释说明。
    await tester.tap(find.byKey(const ValueKey('rule-tip-master')));
    await tester.pump();
    expect(find.text(kMasterRuleTooltip), findsOneWidget);
  });

  testWidgets('面板标题旁 ? 点击展示环境注释说明', (tester) async {
    const tip = '408 环境说明';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              RoomRulePanel(
                title: '408 固定规则',
                titleTooltip: tip,
                rows: const [
                  RuleRowSpec(
                    key: 'lp',
                    label: '初始 LP',
                    options: ['8000'],
                    selected: 0,
                  ),
                ],
                height: 84,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('408 固定规则'), findsOneWidget);
    // 规则行本身不展示 ?。
    expect(find.byKey(const ValueKey('rule-tip-lp')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('rule-title-tip')));
    await tester.pump();
    expect(find.text(tip), findsOneWidget);
  });
}
