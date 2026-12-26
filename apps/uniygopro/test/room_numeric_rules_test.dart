import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duelink/duelink.dart';
import 'package:uniygopro/create_room/models/room_rule_config.dart';
import 'package:uniygopro/create_room/models/rule_rows.dart';
import 'package:uniygopro/create_room/widgets/room_rule_panel.dart';

void main() {
  test('旧自动超时开关不生成未文档化代码', () {
    expect(
      Room233Password.encodeRoomPassword(
        mode: 0,
        roomName: 'a',
        autoDeath: true,
      ),
      'TM3#a',
    );
  });
  test('默认规则省略，双打保留自定义LP，时间仍显式发送', () {
    expect(Room233Password.encodeRoomPassword(mode: 0, roomName: 'a'), 'TM3#a');
    expect(
      Room233Password.encodeRoomPassword(
        mode: 2,
        startLp: 16000,
        roomName: 'a',
      ),
      'T,TM3#a',
    );
    expect(
      Room233Password.encodeRoomPassword(mode: 2, startLp: 8000, roomName: 'a'),
      'T,TM3,LP8000#a',
    );
    expect(Room233Password.tryParseRoomPassword('T#a')!.rules.startLp, 16000);
    expect(
      Room233Password.tryParseRoomPassword('LP4000,T#a')!.rules.startLp,
      4000,
    );
    final tag = const RoomRuleConfig().copyWith(mode: 2);
    expect(tag.lp, 16000);
    expect(tag.copyWith(mode: 0).lp, 8000);
    expect(RoomRuleConfig.fromJson({'time': 0}).time, 60);
  });
  testWidgets('数值规则使用滚轮拨盘选择而非文本输入', (tester) async {
    RoomRuleConfig value = const RoomRuleConfig();
    late StateSetter rebuild;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return Stack(
                children: [
                  RoomRulePanel(
                    left: 0,
                    top: 0,
                    title: '规则',
                    rows: [
                      timeRow(value, (v) => rebuild(() => value = v)),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('180 秒'), findsOneWidget);
    await tester.tap(find.text('180 秒'));
    await tester.pumpAndSettle();

    // 弹出滚轮拨盘，不再出现文本输入框。
    expect(find.byKey(const ValueKey('rule-wheel-time')), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    // 拨到末尾后确定：时限来自预设列表（999 秒），不会接受 0。
    await tester.drag(
      find.byKey(const ValueKey('rule-wheel-time')),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(value.time, 999);
    expect(find.text('999 秒'), findsOneWidget);
  });

  test('旧自定义数值会并入滚轮选项，避免回显丢失', () {
    final row = lpRow(
      const RoomRuleConfig(lp: 5000),
      (_) {},
    );
    expect(row.wheel, isTrue);
    expect(row.options, contains('5000'));
    expect(row.options[row.selected], '5000');
    expect(row.options, containsAll(['4000', '8000', '12000', '16000']));
  });
}
