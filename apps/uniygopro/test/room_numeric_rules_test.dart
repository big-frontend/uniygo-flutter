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
    expect(
      Room233Password.encodeAiHostPassword(mode: 0, autoDeath: true),
      'AI,TM3',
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
  testWidgets('数值输入校验零时限并接受自定义秒数', (tester) async {
    RoomRuleConfig value = const RoomRuleConfig();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              RoomRulePanel(
                left: 0,
                top: 0,
                title: '规则',
                rows: [timeRow(value, (v) => value = v)],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('180'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('请输入 60～999 的整数'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '317');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(value.time, 317);
  });
}
