import 'dart:ui' show PointerDeviceKind;
import 'package:duel_room2/duel_room2.dart';
import 'package:duel_room2/src/cards.dart';
import 'package:duel_room2/src/circuit.dart';
import 'package:duel_room2/src/scenario.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> start(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: RidingDuelPage(soundEnabled: false)),
    );
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
  }

  Finder pile(bool rival, Pile pile) =>
      find.byKey(ValueKey((rival: rival, pile: pile)));
  Finder slot(String origin) => find.byKey(ValueKey(origin));

  testWidgets('桌面预览进入全屏，窗口缩放保持铺满，退出时释放全屏', (tester) async {
    const channel = MethodChannel('uniygo/riding-window');
    final messenger = tester.binding.defaultBinaryMessenger;
    final requests = <bool>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'setActive');
      requests.add(call.arguments as bool);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await start(tester, const Size(2560, 1386));
    for (final size in [const Size(2560, 1386), const Size(2560, 1440)]) {
      tester.view.physicalSize = size;
      await tester.pump();
      final rect = tester.getRect(find.byType(Circuit));
      expect(rect.topLeft.distance, closeTo(0, .5));
      expect(rect.width, closeTo(size.width, .5));
      expect(rect.height, closeTo(size.height, .5));
      expect(requests, [true]);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    expect(requests, [true, false]);
  }, variant: TargetPlatformVariant.desktop());

  for (final size in [
    const Size(1600, 900),
    const Size(1920, 1200),
    const Size(2520, 1080),
  ]) {
    testWidgets('满场查阅和战斗 $size', (tester) async {
      await start(tester, size);
      expect(find.text('场况'), findsNothing);
      for (final side in ['我方', '对方']) {
        for (final row in ['怪兽', '盖卡']) {
          for (int i = 1; i <= 5; i++) {
            expect(slot('$side$row  /  第 $i 列').hitTestable(), findsOneWidget);
          }
        }
      }
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(tester.getCenter(slot('对方盖卡  /  第 4 列')));
      await tester.pump();
      expect(find.text('未公开卡片'), findsOneWidget);
      await mouse.removePointer();
      await tester.pump();
      await tap(tester, slot('我方盖卡  /  第 3 列'));
      await tap(tester, find.text('发动盖卡'));
      expect(slot('我方盖卡  /  第 3 列'), findsNothing);
      await tap(tester, find.text('进入战斗'));
      expect(find.text('预计伤害  1400'), findsOneWidget);
      await tester.tap(slot('对方怪兽  /  第 5 列'), buttons: 2);
      await tester.pump();
      expect(
        tester.widget<Inspector>(find.byType(Inspector)).info.card,
        RideCard.falcon,
      );
      expect(find.text('预计伤害  1400'), findsOneWidget);
      await tap(tester, pile(false, Pile.grave));
      expect(find.text('我方墓地'), findsOneWidget);
      await tap(tester, slot('我方墓地  /  #19'));
      expect(
        tester.widget<Inspector>(find.byType(Inspector)).info.card,
        RideCard.boost,
      );
      await tap(tester, find.byIcon(Icons.chevron_right_rounded));
      expect(slot('我方墓地  /  #10').hitTestable(), findsOneWidget);
      await tap(tester, pile(false, Pile.extra));
      expect(slot('我方额外卡组  /  #14').hitTestable(), findsOneWidget);
      await tap(tester, pile(false, Pile.grave));
      expect(slot('我方墓地  /  #10').hitTestable(), findsOneWidget);
      await tap(tester, pile(true, Pile.extra));
      expect(find.text('对方额外卡组未公开'), findsOneWidget);
      await tap(tester, pile(true, Pile.banished));
      await tap(tester, slot('对方除外  /  #4'));
      expect(find.text('未公开卡片'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('预计伤害  1400'), findsOneWidget);
      await tap(tester, slot('对方怪兽  /  第 1 列'));
      await tap(tester, find.text('宣言攻击'));
      expect(slot('对方怪兽  /  第 1 列'), findsNothing);
      await tap(tester, slot('我方怪兽  /  第 4 列'));
      await tap(tester, slot('对方怪兽  /  第 3 列'));
      await tap(tester, find.text('宣言攻击'));
      expect(find.text('挑战成功'), findsOneWidget);
    });
  }
  testWidgets('从菜单切换同调挑战并完成原有流程', (tester) async {
    await start(tester, const Size(1920, 1080));
    for (final s in ['菜单', '切换到同调挑战', '同调召唤', '继续决斗']) {
      await tap(tester, find.text(s));
    }
    await tap(tester, pile(false, Pile.grave));
    expect(find.text('#2'), findsOneWidget);
    await tap(tester, find.text('返回手牌'));
    await tap(tester, find.byKey(const ValueKey(RideCard.boost)));
    for (final s in ['发动魔法', '进入战斗', '全员攻击', '重新挑战']) {
      await tap(tester, find.text(s));
    }
    expect(find.text('同调召唤'), findsOneWidget);
  });
}
