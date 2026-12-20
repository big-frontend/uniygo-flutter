import 'package:biz/duel/states/action_menu_state.dart';
import 'package:duel_room1/field/widgets/menus/phase_action_menu.dart';
import 'package:duel_room1/field/widgets/menus/action_menu.dart';
import 'package:duel_room1/field/widgets/menus/action_popover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(
  List<ActionMenuEntry> actions, {
  VoidCallback? onClose,
  Widget? menu,
}) => MaterialApp(
  home: Scaffold(
    body: SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox(
          width: 1280,
          height: 800,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(1280, 800)),
            child: Material(
              child: Center(
                child:
                    menu ?? PhaseActionMenu(actions: actions, onClose: onClose),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('手牌和场地操作菜单只展示按钮，不展示标题', (tester) async {
    var taps = 0;
    final actions = [ActionMenuEntry(label: '发动效果', onTap: () => taps++)];
    for (final menu in [
      ActionMenu(actions: actions),
      ActionPopover(actions: actions),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Center(child: menu)),
        ),
      );
      expect(find.text('可执行操作'), findsNothing);
      await tester.tap(find.text('发动效果'));
    }
    expect(taps, 2);
  });

  testWidgets('点击菜单外收起，不触发任何阶段操作', (tester) async {
    var closed = false;
    var executed = false;
    await tester.pumpWidget(
      _host([
        ActionMenuEntry(label: '进入主要阶段2', onTap: () => executed = true),
        ActionMenuEntry(label: '结束回合', onTap: () => executed = true),
      ], onClose: () => closed = true),
    );
    await tester.tapAt(const Offset(10, 10));
    expect(closed, isTrue);
    expect(executed, isFalse);
  });

  testWidgets('没有可用操作时隐藏阶段菜单', (tester) async {
    await tester.pumpWidget(_host(const []));
    expect(find.byKey(const ValueKey('phase-action-menu')), findsNothing);
  });

  for (final viewport in [
    const Size(844, 390),
    const Size(640, 320),
    const Size(1280, 800),
  ]) {
    testWidgets('缩放到 $viewport 后阶段菜单与手牌菜单使用相同尺寸', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var battle = 0;
      var end = 0;
      final actions = [
        ActionMenuEntry(label: '进入战斗阶段', onTap: () => battle++),
        ActionMenuEntry(label: '结束回合', onTap: () => end++),
      ];
      await tester.pumpWidget(
        _host(actions, menu: ActionMenu(actions: actions)),
      );
      final reference = tester.getRect(
        find.byKey(const ValueKey('action-menu')),
      );
      final referenceFirst = tester.getRect(
        find.widgetWithText(TextButton, '进入战斗阶段'),
      );
      final referenceSecond = tester.getRect(
        find.widgetWithText(TextButton, '结束回合'),
      );
      await tester.pumpWidget(_host(actions));
      final first = tester.getRect(find.widgetWithText(TextButton, '进入战斗阶段'));
      final second = tester.getRect(find.widgetWithText(TextButton, '结束回合'));
      final menu = tester.getRect(
        find.byKey(const ValueKey('phase-action-menu')),
      );
      expect(menu.size, reference.size);
      expect(first.size, referenceFirst.size);
      expect(second.size, referenceSecond.size);
      expect(
        second.top - first.bottom,
        closeTo(referenceSecond.top - referenceFirst.bottom, .001),
      );
      expect(find.byType(Icon), findsNothing);
      expect(find.text('阶段操作'), findsNothing);
      await tester.tapAt(Offset(first.center.dx, first.bottom - 2));
      expect(battle, 1);
      expect(end, 0);
      await tester.tapAt(
        Offset(first.center.dx, (first.bottom + second.top) / 2),
      );
      expect(battle, 1);
      expect(end, 0);
      await tester.tapAt(Offset(second.center.dx, second.top + 2));
      expect(end, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
